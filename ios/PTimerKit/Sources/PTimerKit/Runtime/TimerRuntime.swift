// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Combine
import Foundation
import PTimerCore

/// The pure, platform-neutral timer runtime extracted from the app's
/// `TimerManager`. It owns the live `[TimerState]` collection and the
/// start/pause/resume/tick/reconcile/remove transitions, emits completion
/// effects through injected protocols (alert / notification / persistence),
/// and publishes `timers` for an observer to bind to.
///
/// It deliberately contains **no** OS I/O: no `RunLoop`/`Timer` scheduling,
/// no UIKit, no UserNotifications, no ActivityKit. The app's `TimerManager`
/// owns those, drives `tick()` from a `RunLoop` timer, and starts/stops that
/// loop based on `timers`.
@MainActor
public final class TimerRuntime: ObservableObject {
    @Published public private(set) var timers: [TimerState] = []

    public var currentDate: Date {
        dateProvider()
    }

    public private(set) var startSaveResult: TimerSnapshotSaveResult = .saved

    private let dateProvider: () -> Date
    private let completionAlertService: TimerCompletionAlerting
    private let completionNotificationScheduler: TimerCompletionNotificationScheduling
    private let persistenceStore: TimerPersistenceStoring
    private var hasRestoredPersistedTimers = false
    /// Instant of the last foreground-tick reconciliation, used to detect
    /// pre-alert crossings within `(lastForegroundTickDate, now]`. `nil` until
    /// the first foreground tick so a freshly restored runtime never replays
    /// pre-alerts that already passed.
    private var lastForegroundTickDate: Date?

    public init(
        dateProvider: @escaping () -> Date = Date.init,
        completionAlertService: TimerCompletionAlerting = NoOpTimerCompletionAlertService(),
        completionNotificationScheduler: TimerCompletionNotificationScheduling = NoOpTimerCompletionScheduler(),
        persistenceStore: TimerPersistenceStoring = NoOpTimerPersistenceStore()
    ) {
        self.dateProvider = dateProvider
        self.completionAlertService = completionAlertService
        self.completionNotificationScheduler = completionNotificationScheduler
        self.persistenceStore = persistenceStore

        restorePersistedTimersIfNeeded()
    }

    /// Paused-only collections still need ticks for the resume countdown
    /// and automatic expiration; terminal-only collections can stop ticking.
    public var needsTicking: Bool {
        timers.contains { $0.status == .running || $0.status == .paused }
    }

    @discardableResult
    public func start(id: UUID = UUID(), duration: TimeInterval) -> UUID? {
        // Per Timer Spec §1.2, the system rejects creation with non-positive,
        // non-finite, or NaN duration values. `> 0` admits `+Infinity`
        // (`.infinity > 0` is true) so `isFinite` must be checked explicitly.
        // NaN comparisons return false in both directions, so the `> 0` guard
        // already rejects NaN.
        guard duration.isFinite, duration > 0 else {
            return nil
        }

        if timers.contains(where: { $0.id == id }) { return id }
        let now = dateProvider()
        let candidate = startCandidate(id: id, duration: duration, now: now)
        startSaveResult = persistenceStore.saveChangedSnapshot(.init(timers: candidate))
        guard startSaveResult == .saved, let started = candidate.last else { return nil }

        let pausedIDs = timers.filter { $0.status == .paused }.map(\.id)
        pausedIDs.forEach { completionNotificationScheduler.cancelCompletionNotification(forTimerID: $0) }
        timers = candidate
        completionNotificationScheduler.requestAuthorizationIfNeeded()
        completionNotificationScheduler.scheduleCompletionNotification(for: started)
        return id
    }

    private func startCandidate(id: UUID, duration: TimeInterval, now: Date) -> [TimerState] {
        let previous = timers.map { state in
            state.status == .paused
                ? state.updatingStatus(at: now).canceled(at: now, reason: .newTimerStarted)
                : state
        }
        return previous + [
            TimerState(id: id, duration: duration, startDate: now,
                       endDate: now.addingTimeInterval(duration), pausedRemainingTime: nil,
                       pausedAt: nil, status: .running),
        ]
    }

    @discardableResult
    public func pause(id: UUID) -> TimerSnapshotSaveResult {
        change(id: id) { $0.pausing(at: $1) }
    }

    @discardableResult
    public func resume(id: UUID) -> TimerSnapshotSaveResult {
        change(id: id) { $0.resume(at: $1) }
    }

    /// Cancels a running or paused timer, transitioning it to the
    /// terminal `canceled` record (kept in `timers`, unlike `remove`).
    /// Pending completion notifications are dropped because the timer
    /// will no longer finish. Already-terminal timers are left intact.
    @discardableResult
    public func cancel(id: UUID) -> TimerSnapshotSaveResult {
        change(id: id) { state, now in
            (state.status == .paused ? state.updatingStatus(at: now) : state).canceled(at: now)
        }
    }

    /// Saves a requested change first and applies it only once saved, so a
    /// failed save leaves every timer and alert as it was (TIMER-SAVE-001, -002).
    private func change(
        id: UUID,
        _ transition: (TimerState, Date) -> TimerState
    ) -> TimerSnapshotSaveResult {
        let now = dateProvider()
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return .saved }

        let previous = timers[index]
        var changed = timers
        changed[index] = transition(previous, now)
        // Nothing changes, or time already decided this outcome, which does
        // not depend on saving (TIMER-SAVE-003).
        let isDecidedByTime = [previous, previous.updatingStatus(at: now)].contains(changed[index])
        if !isDecidedByTime {
            let result = persistenceStore.saveChangedSnapshot(.init(timers: changed))
            guard result == .saved else { return result }
        }

        timers = changed
        if changed[index].status != .running {
            completionNotificationScheduler.cancelCompletionNotification(forTimerID: id)
        } else if previous.status != .running {
            completionNotificationScheduler.requestAuthorizationIfNeeded()
            completionNotificationScheduler.scheduleCompletionNotification(for: changed[index])
        }
        if isDecidedByTime { persistTimers() }
        return .saved
    }

    public func tick(now: Date? = nil) {
        guard !timers.isEmpty else {
            return
        }

        let currentDate = now ?? dateProvider()
        // Regular foreground ticking keeps timer state fresh and is allowed to
        // emit foreground completion alerts when a running timer finishes now.
        applyRunningStateReconciliation(
            now: currentDate,
            shouldEmitCompletionAlerts: true
        )
    }

    public func reconcile(now: Date? = nil) {
        guard !timers.isEmpty else {
            return
        }

        let currentDate = now ?? dateProvider()
        // Foreground reactivation runs while the same process is still alive.
        // Relaunch restore happens only once in init and must
        // not be re-entered from lifecycle hooks like this.
        applyRunningStateReconciliation(
            now: currentDate,
            shouldEmitCompletionAlerts: false
        )
    }

    @discardableResult
    public func removeCompletedTimers() -> TimerSnapshotSaveResult {
        let currentDate = dateProvider()
        return remove(ids: Set(timers.filter { $0.status(at: currentDate) == .completed }.map(\.id)))
    }

    @discardableResult
    public func remove(id: UUID) -> TimerSnapshotSaveResult {
        remove(ids: [id])
    }

    private func remove(ids: Set<UUID>) -> TimerSnapshotSaveResult {
        let remaining = timers.filter { !ids.contains($0.id) }
        guard remaining.count != timers.count else { return .saved }
        let result = persistenceStore.saveChangedSnapshot(.init(timers: remaining))
        guard result == .saved else { return result }
        timers = remaining
        ids.forEach { completionNotificationScheduler.cancelCompletionNotification(forTimerID: $0) }
        return .saved
    }

    public func acknowledgeCancellationNotices(ids: Set<UUID>) {
        guard timers.contains(where: { ids.contains($0.id) && $0.cancellationNoticePending }) else {
            return
        }
        timers = timers.map { state in
            ids.contains(state.id) ? state.acknowledgingCancellationNotice() : state
        }
        persistTimers()
    }

    private func completionEvent(
        from previous: TimerState,
        to updated: TimerState
    ) -> TimerCompletionEvent? {
        guard previous.status == .running,
              updated.status == .completed,
              let completionDate = updated.endDate else {
            return nil
        }

        return TimerCompletionEvent(
            timerID: updated.id,
            completionDate: completionDate
        )
    }

    /// Emits a pre-alert event for every pre1 crossing in
    /// `(lastForegroundTickDate, now]`. Only timers that were running before
    /// this tick are considered, and only the pre1 stage is emitted; pre2 is a
    /// not-foreground-only escalation handled by the background scheduler. With
    /// `lastTick == nil` (the first foreground tick) no window exists yet, so
    /// nothing is emitted and the baseline is simply established by the caller.
    private func emitForegroundPreAlerts(
        from previousTimers: [TimerState],
        since lastTick: Date?,
        now currentDate: Date
    ) {
        guard let lastTick else {
            return
        }

        for state in previousTimers where state.status == .running {
            guard let endDate = state.endDate else {
                continue
            }

            let preAlerts = TimerAlertSchedule
                .alerts(duration: state.duration, endDate: endDate)
                .filter { $0.stage == .pre1 }

            for alert in preAlerts where alert.fireDate > lastTick && alert.fireDate <= currentDate {
                completionAlertService.handlePreAlert(
                    TimerPreAlertEvent(
                        timerID: state.id,
                        stage: alert.stage,
                        secondsBeforeCompletion: alert.secondsBeforeCompletion
                    )
                )
            }
        }
    }

    private func applyRunningStateReconciliation(
        now currentDate: Date,
        shouldEmitCompletionAlerts: Bool
    ) {
        // Running timers may complete; expired pauses become canceled without
        // emitting a completion event. Frozen exposure time is never consumed.
        let previousTimers = timers
        let transitionResult = timers.map { state in
            let updated = state.updatingStatus(at: currentDate)
            if state.status == .paused && updated.status == .canceled {
                completionNotificationScheduler.cancelCompletionNotification(forTimerID: state.id)
            }
            return (updated, completionEvent(from: state, to: updated))
        }

        timers = transitionResult.map(\.0)

        if shouldEmitCompletionAlerts {
            // Foreground pre-alerts (PTIMER-73) fire before completion alerts so
            // a crossing and a completion in the same tick keep their natural
            // order. pre2 is intentionally never emitted here: it is a
            // not-foreground-only escalation delivered solely as a background
            // notification.
            emitForegroundPreAlerts(
                from: previousTimers,
                since: lastForegroundTickDate,
                now: currentDate
            )
            transitionResult
                .compactMap(\.1)
                .forEach(completionAlertService.handleTimerCompletion)
        }

        // Advance the foreground-tick window regardless of branch so a
        // background reactivation (`shouldEmitCompletionAlerts == false`) moves
        // the window forward without replaying already-passed pre-alerts.
        lastForegroundTickDate = currentDate

        transitionResult
            .filter { $0.1 != nil }
            .forEach { updated, _ in
                completionNotificationScheduler.cancelCompletionNotification(
                    forTimerID: updated.id
                )
            }

        persistTimers()
    }

    private func restorePersistedTimersIfNeeded() {
        guard !hasRestoredPersistedTimers else {
            return
        }

        hasRestoredPersistedTimers = true

        guard let snapshot = persistenceStore.loadSnapshot() else {
            return
        }

        let currentDate = dateProvider()
        timers = snapshot.timers.map { $0.restore(at: currentDate) }

        // Relaunch restore is deterministic and init-only: it reads the
        // saved snapshot once, reconciles only running timers against wall
        // clock time, cancels expired pauses at their deadlines, and writes
        // the normalized result back as the new source. Notices stay pending
        // until an active app surface actually presents them.
        persistTimers()
    }

    private func persistTimers() {
        guard !timers.isEmpty else {
            persistenceStore.clearSnapshot()
            return
        }

        persistenceStore.saveSnapshot(
            PersistentTimerCollectionSnapshot(timers: timers)
        )
    }
}
