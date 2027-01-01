// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Combine
import Foundation
import os
import UIKit
import PTimerCore
import PTimerKit

@MainActor
struct SystemTimerCompletionFeedbackPlayer: TimerCompletionFeedbackPlaying {
    private let alarmPlayer: TimerAlarmAudioPlaying

    init(alarmPlayer: TimerAlarmAudioPlaying = AVAudioTimerAlarmPlayer()) {
        self.alarmPlayer = alarmPlayer
    }

    func playCompletionFeedback(for timerID: UUID) {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
        // App-owned playback (AVAudioSession .playback) so a foreground
        // completion is audible even in silent mode (PTIMER-73), unlike the
        // ring-switch-obeying system sound it replaces.
        alarmPlayer.playCompletionAlarm(for: timerID)
    }

    /// Foreground pre1 feedback (PTIMER-73): haptic-first and silent. A medium
    /// impact stands in for "completion approaching" without competing with the
    /// stronger success haptic + sound reserved for actual completion.
    func playPreAlertFeedback() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred()
    }
}

@MainActor
final class ForegroundTimerCompletionAlertService: TimerCompletionAlerting {
    private let feedbackPlayer: TimerCompletionFeedbackPlaying
    private let applicationStateProvider: @MainActor () -> UIApplication.State
    private let dateProvider: () -> Date

    /// A completion older than this when it reaches us is treated as a stale,
    /// caught-up event (a timer that finished while the app was backgrounded)
    /// rather than a live one, so its alarm is suppressed (PTIMER-73).
    private static let liveCompletionGracePeriod: TimeInterval = 2

    init(
        feedbackPlayer: TimerCompletionFeedbackPlaying,
        applicationStateProvider: @escaping @MainActor () -> UIApplication.State = {
            UIApplication.shared.applicationState
        },
        dateProvider: @escaping () -> Date = Date.init
    ) {
        self.feedbackPlayer = feedbackPlayer
        self.applicationStateProvider = applicationStateProvider
        self.dateProvider = dateProvider
    }

    func handleTimerCompletion(_ event: TimerCompletionEvent) {
        // Only a live foreground completion rings (PTIMER-73). Background/locked
        // completions are delivered by local notifications, not here. The risk
        // this guards against: after a timer finishes while backgrounded, the
        // suspended RunLoop tick fires a catch-up `tick()` on app return, which
        // emits this completion late while the app is now active. Without the
        // freshness check that would play a stale alarm minutes after the fact —
        // the worst-case behavior reported on device. App-return reconciliation
        // still updates the timer's completed state silently.
        guard applicationStateProvider() == .active else {
            return
        }
        guard dateProvider().timeIntervalSince(event.completionDate) <= Self.liveCompletionGracePeriod else {
            return
        }
        feedbackPlayer.playCompletionFeedback(for: event.timerID)
    }

    func handlePreAlert(_ event: TimerPreAlertEvent) {
        // Pre-alerts are foreground perception only; the runtime already
        // restricts emission to pre1. Mirror completion's active-state guard so
        // a backgrounded process never buzzes silently.
        guard applicationStateProvider() == .active else {
            return
        }

        feedbackPlayer.playPreAlertFeedback()
    }
}

@MainActor
final class TimerManager: ObservableObject, TimerManaging {
    @Published private(set) var timers: [TimerState] = []

    var timersPublisher: AnyPublisher<[TimerState], Never> { $timers.eraseToAnyPublisher() }

    var currentDate: Date {
        runtime.currentDate
    }

    var startSaveResult: TimerSnapshotSaveResult { runtime.startSaveResult }

    private let tickInterval: TimeInterval
    private let runtime: TimerRuntime
    private var timer: Timer?
    private var cancellable: AnyCancellable?

    init(
        tickInterval: TimeInterval = 0.1,
        dateProvider: @escaping () -> Date = Date.init,
        completionAlertService: TimerCompletionAlerting = NoOpTimerCompletionAlertService(),
        completionNotificationScheduler: TimerCompletionNotificationScheduling = NoOpTimerCompletionScheduler(),
        persistenceStore: TimerPersistenceStoring = NoOpTimerPersistenceStore()
    ) {
        self.tickInterval = tickInterval
        self.runtime = TimerRuntime(
            dateProvider: dateProvider,
            completionAlertService: completionAlertService,
            completionNotificationScheduler: completionNotificationScheduler,
            persistenceStore: persistenceStore
        )

        // Mirror the pure runtime's published timers onto this coordinator so
        // existing SwiftUI/Combine observers of `TimerManager.$timers` keep
        // working unchanged.
        cancellable = runtime.$timers
            .sink { [weak self] states in
                self?.timers = states
            }

        // The runtime may have restored running timers in its initializer;
        // start the RunLoop ticking loop if so.
        reconcileTickingLoop()
    }

    @discardableResult
    func start(id: UUID = UUID(), duration: TimeInterval) -> UUID? {
        let result = runtime.start(id: id, duration: duration)
        reconcileTickingLoop()
        return result
    }

    @discardableResult
    func pause(id: UUID) -> TimerSnapshotSaveResult {
        let result = runtime.pause(id: id)
        reconcileTickingLoop()
        return result
    }

    @discardableResult
    func resume(id: UUID) -> TimerSnapshotSaveResult {
        let result = runtime.resume(id: id)
        reconcileTickingLoop()
        return result
    }

    func tick(now: Date? = nil) {
        runtime.tick(now: now)
        reconcileTickingLoop()
    }

    func reconcile(now: Date? = nil) {
        runtime.reconcile(now: now)
        reconcileTickingLoop()
    }

    func acknowledgeCancellationNotices(ids: Set<UUID>) {
        runtime.acknowledgeCancellationNotices(ids: ids)
    }

    @discardableResult
    func removeCompletedTimers() -> TimerSnapshotSaveResult {
        let result = runtime.removeCompletedTimers()
        reconcileTickingLoop()
        return result
    }

    @discardableResult
    func cancel(id: UUID) -> TimerSnapshotSaveResult {
        let result = runtime.cancel(id: id)
        reconcileTickingLoop()
        return result
    }

    @discardableResult
    func remove(id: UUID) -> TimerSnapshotSaveResult {
        let result = runtime.remove(id: id)
        reconcileTickingLoop()
        return result
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: - RunLoop ticking (OS I/O)

    /// Starts the RunLoop ticking loop while a timer is running or paused and stops it
    /// otherwise. This is the only timer responsibility that requires OS I/O;
    /// every state transition lives in `TimerRuntime`.
    private func reconcileTickingLoop() {
        if runtime.needsTicking {
            ensureTimerLoop()
        } else {
            stopLoop()
        }
    }

    private func ensureTimerLoop() {
        guard timer == nil else {
            return
        }

        let timer = Timer(timeInterval: tickInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }

        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopLoop() {
        timer?.invalidate()
        timer = nil
    }
}

/// UserDefaults-backed timer persistence. OS I/O adapter — kept in the app
/// target (not in PTimerCore, which must stay Android-portable).
struct UserDefaultsTimerPersistenceStore: TimerPersistenceStoring {
    private let userDefaults: UserDefaults
    private let snapshotKey: String
    private let quarantineKey: String
    private let encoder = JSONEncoder()
    private static let log = Logger(subsystem: "com.sangwook.ptimer", category: "persistence")

    init(
        userDefaults: UserDefaults = .standard,
        snapshotKey: String = "ptimer.timer-state.snapshot"
    ) {
        self.userDefaults = userDefaults
        self.snapshotKey = snapshotKey
        self.quarantineKey = snapshotKey + ".quarantine"
    }

    // PTIMER-215: per-record, version-gated decode. One timer with an unknown
    // status token is dropped; the rest of the collection survives. On a
    // decode failure the raw payload is quarantined before any save can
    // overwrite it, and a signal is logged. Storage key is unchanged.
    func loadSnapshot() -> PersistentTimerCollectionSnapshot? {
        guard let data = userDefaults.data(forKey: snapshotKey) else {
            return nil
        }

        let result = PersistentTimerCollectionSnapshot.decode(from: data)
        if result.indicatesFailure {
            userDefaults.set(data, forKey: quarantineKey)
            Self.log.error(
                """
                Timer state decode degraded: outcome=\(result.outcome.rawValue, privacy: .public) \
                dropped=\(result.droppedRecordCount, privacy: .public); raw payload quarantined.
                """
            )
        }
        return result.snapshot
    }

    func saveSnapshot(_ snapshot: PersistentTimerCollectionSnapshot) {
        guard let data = try? encoder.encode(snapshot) else {
            return
        }

        userDefaults.set(data, forKey: snapshotKey)
    }

    func clearSnapshot() {
        // Clears the live collection only. TimerRuntime calls this whenever
        // the timer set empties (a normal remove-to-empty, including right
        // after restoring an all-records-dropped snapshot), so it must not
        // destroy the quarantine; the quarantine is replaced only by a later
        // failed load.
        userDefaults.removeObject(forKey: snapshotKey)
    }
}
