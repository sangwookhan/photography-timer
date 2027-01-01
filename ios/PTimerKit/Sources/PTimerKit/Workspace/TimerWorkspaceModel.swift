// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Combine
import Foundation
import PTimerCore

/// `TimerWorkspaceModel` owns the timer-workspace slice. The model owns:
/// - the `any TimerManaging` instance (the live timer state machine)
/// - timer metadata persistence (the `*Storing` store + the
///   `timerMetadata` dict + `nextTimerOrder`)
/// - the published `timers: [RunningTimerItem]` collection that views
///   bind to
/// - the timer lifecycle operations the ViewModel previously hosted
///   (`pause` / `resume` / `remove` / `clearCompletedTimers` /
///   `start(id:duration:name:basisSummary:)`)
/// - the `completedRelativeTimeFormatter` used to drive the
///   terminal "N minutes ago" refresh schedule for completed and
///   canceled history rows.
///
/// This model carries timer state only. Cross-cutting "start timer
/// from calculation result" wiring belongs to `WorkspaceCoordinator`
/// and the view-model facade.
@MainActor
public final class TimerWorkspaceModel: ObservableObject {
    @Published public private(set) var timers: [RunningTimerItem] = []

    /// Exposed to the ViewModel so it can construct the "Tri-X 400 - 2s"
    /// timer name from the active calc/film state before delegating to
    /// `start(id:duration:metadata:)`. Kept private(set) — only the
    /// model mutates it via persistence + lifecycle paths.
    public private(set) var nextTimerOrder = 1

    public let sessions: ShootingSessionLedger
    /// False where the build does not provide the shooting record capability
    /// (SESSION-AVAIL-001). Screens read it to leave out every session surface.
    public let isShootingSessionEnabled: Bool
    @Published public var shortenedSessionIntervals = false {
        didSet { timingStore.saveShortenedIntervals(shortenedSessionIntervals) }
    }
    private let timingStore: ShootingSessionTimingStoring
    private let noteStore: ShootingSessionNoteStoring
    /// Sessions kept in History by a note while they have no timers.
    @Published public private(set) var sessionEntries: [ShootingSessionHistoryEntry] = []
    private var sessionEntryInputs: (timerIDs: Set<UUID>, memberships: Int)?
    @Published public private(set) var failureNotice: TimerFailureNotice?

    public let cancellationNotice: TimerCancellationNoticeModel
    public let timerManager: any TimerManaging

    private let metadataPersistenceStore: TimerMetadataPersistenceStoring
    private let completedRelativeTimeFormatter = CompletedRelativeTimeFormatter()
    private var timerMetadata: [UUID: TimerMetadataEntry] = [:]
    private var cancellables: Set<AnyCancellable> = []
    private var completedTimeContextRefreshTimer: Timer?

    /// Closure used to derive the human-readable fallback name for a
    /// timer whose metadata entry was not registered (e.g., a timer
    /// that survived a relaunch where the metadata snapshot was
    /// cleared). Provided as a closure so the model can format a
    /// fallback timer label without holding a direct reference to
    /// `ExposureCalculator`.
    private let defaultName: (TimeInterval) -> String

    public init(
        timerManager: any TimerManaging,
        metadataPersistenceStore: TimerMetadataPersistenceStoring,
        defaultName: @escaping (TimeInterval) -> String,
        sessionStore: ShootingSessionStoring = NoOpShootingSessionStore(),
        timingStore: ShootingSessionTimingStoring = NoOpShootingSessionTimingStore(),
        noteStore: ShootingSessionNoteStoring = NoOpShootingSessionNoteStore(),
        isShootingSessionEnabled: Bool = true
    ) {
        self.isShootingSessionEnabled = isShootingSessionEnabled
        self.noteStore = noteStore
        self.timingStore = timingStore
        self.shortenedSessionIntervals = timingStore.loadShortenedIntervals()
        self.sessions = ShootingSessionLedger(store: sessionStore)
        self.cancellationNotice = TimerCancellationNoticeModel(timerManager: timerManager)
        self.timerManager = timerManager
        self.metadataPersistenceStore = metadataPersistenceStore
        self.defaultName = defaultName

        restorePersistedTimerMetadata()
        timerManager.timersPublisher
            .sink { [weak self] states in
                MainActor.assumeIsolated { self?.syncTimers(with: states) }
            }
            .store(in: &cancellables)
    }

    // MARK: - Lifecycle

    /// Starts a timer with the given metadata. Returns the timer's id
    /// on success; nil if `any TimerManaging` rejected the duration.
    /// The model writes metadata before calling `any TimerManaging`, rolls
    /// metadata back on failure, and bumps `nextTimerOrder` on success.
    @discardableResult
    public func startTimer(
        id: UUID = UUID(),
        duration: TimeInterval,
        name: String,
        basisSummary: String,
        cameraSlot: CameraSlotIdentity? = nil,
        filmDisplayName: String? = nil,
        filmProfileQualifier: String? = nil,
        exposureSource: ExposureTimerSource? = nil,
        isOutsideManufacturerGuidance: Bool = false,
        customProfileSummary: String? = nil,
        selectedModelLabel: String? = nil,
        ndStops: Double? = nil,
        baseShutterSeconds: TimeInterval? = nil,
        adjustedShutterSeconds: TimeInterval? = nil,
        filterSummary: [FilterSummaryEntry]? = nil,
        filterReferenceText: String? = nil
    ) -> UUID? {
        guard duration.isFinite, duration > 0 else { return nil }
        failureNotice = nil
        let order = nextTimerOrder
        timerMetadata[id] = TimerMetadataEntry(
            order: order,
            name: name,
            basisSummary: basisSummary,
            cameraSlot: cameraSlot,
            filmDisplayName: filmDisplayName,
            filmProfileQualifier: filmProfileQualifier,
            exposureSource: exposureSource,
            isOutsideManufacturerGuidance: isOutsideManufacturerGuidance,
            customProfileSummary: customProfileSummary,
            selectedModelLabel: selectedModelLabel,
            ndStops: ndStops,
            baseShutterSeconds: baseShutterSeconds,
            adjustedShutterSeconds: adjustedShutterSeconds,
            filterSummary: filterSummary,
            filterReferenceText: filterReferenceText,
            sessionActivity: isShootingSessionEnabled
                ? .init(startedAt: timerManager.currentDate, policy: sessionPolicy)
                : nil
        )
        let preparation = metadataPersistenceStore.savePreparingSnapshot(metadataSnapshot(nextOrder: order + 1))
        guard preparation == .saved else {
            handleStartFailure(id: id, outcome: preparation)
            return nil
        }
        guard timerManager.start(id: id, duration: duration) != nil else {
            handleStartFailure(id: id, outcome: timerManager.startSaveResult)
            return nil
        }
        nextTimerOrder += 1
        persistTimerMetadata()
        return id
    }

    /// Starts a fresh timer from the source's full duration and captured
    /// setup, with a new identity and order. Running and terminal sources
    /// remain unchanged; a successful start cancels paused sources under
    /// the common pause policy. Returns nil if the duration is rejected.
    @discardableResult
    public func startTimer(
        cloning source: RunningTimerItem,
        id: UUID = UUID()
    ) -> UUID? {
        startTimer(cloningMetadataFrom: source, id: id)
    }

    /// Shared body for the Clone path: starts a new timer that reuses
    /// `source`'s duration and identity-bearing metadata.
    @discardableResult
    private func startTimer(
        cloningMetadataFrom source: RunningTimerItem,
        id: UUID
    ) -> UUID? {
        startTimer(
            id: id,
            duration: source.duration,
            name: source.name,
            basisSummary: source.basisSummary,
            cameraSlot: source.cameraSlot,
            filmDisplayName: source.filmDisplayName,
            filmProfileQualifier: source.filmProfileQualifier,
            exposureSource: source.exposureSource,
            isOutsideManufacturerGuidance: source.isOutsideManufacturerGuidance,
            customProfileSummary: source.customProfileSummary,
            selectedModelLabel: source.selectedModelLabel,
            ndStops: source.ndStops,
            baseShutterSeconds: source.baseShutterSeconds,
            adjustedShutterSeconds: source.adjustedShutterSeconds,
            filterSummary: source.filterSummary,
            filterReferenceText: source.filterReferenceText
        )
    }

    private func handleStartFailure(id: UUID, outcome: TimerSnapshotSaveResult) {
        timerMetadata.removeValue(forKey: id)
        failureNotice = .start(outcome)
    }

    public func dismissFailureNotice() { failureNotice = nil }

    /// Explains a change that was not saved. Returns whether it was saved.
    @discardableResult
    private func finishChange(_ result: TimerSnapshotSaveResult) -> Bool {
        guard result == .saved else {
            failureNotice = .change(result)
            return false
        }
        return true
    }

    public func sessionLabel(for timerID: UUID) -> String {
        if let membership = sessions.membership(for: timerID) { return sessions.title(for: membership.sessionID) }
        return timerMetadata[timerID]?.sessionActivity == nil
            ? String(localized: "Unassigned") : String(localized: "Session pending")
    }

    public func makeNoteModel(for sessionID: UUID) -> ShootingSessionNoteModel {
        let timerManager = timerManager
        return ShootingSessionNoteModel(
            sessionID: sessionID,
            store: noteStore,
            now: { timerManager.currentDate },
            onSaved: { [weak self] in self?.reloadSessionEntries() }
        )
    }

    /// Opens the note of the session that shooting now would continue, or an
    /// input for a new session. Its saves count as session activity.
    public func makeShootingNoteModel() -> ShootingSessionNoteModel {
        retrySessionAssignments()
        let timerManager = timerManager
        let sessions = sessions
        let sessionID: UUID
        let state: ShootingSessionNoteModel.SessionState
        switch sessions.noteDestination(at: timerManager.currentDate, policy: sessionPolicy) {
        case .existing(let id): (sessionID, state) = (id, .existing)
        case .new(let id): (sessionID, state) = (id, .new)
        case .unavailable: (sessionID, state) = (UUID(), .unavailable)
        }
        return ShootingSessionNoteModel(
            sessionID: sessionID,
            sessionState: state,
            store: noteStore,
            now: { timerManager.currentDate },
            activity: .init(
                prepare: { sessions.prepareForNote(in: sessionID) },
                record: { sessions.recordNoteActivity(in: sessionID, at: $0) }
            ),
            onSaved: { [weak self] in self?.reloadSessionEntries() }
        )
    }

    private var sessionPolicy: ShootingSessionPolicy { shortenedSessionIntervals ? .shortened : .normal }

    /// The shooting screen reaches History through timer cards, so it needs
    /// its own entry when only sessions with notes remain.
    public var showsHistoryCard: Bool { isShootingSessionEnabled && timers.isEmpty && !sessionEntries.isEmpty }

    /// Fires when a failure notice or a session entry changes what screens show.
    var screenStateChanges: AnyPublisher<Void, Never> {
        $failureNotice.dropFirst().map { _ in }
            .merge(with: $sessionEntries.dropFirst().map { _ in })
            .eraseToAnyPublisher()
    }

    /// Runs on every timer tick; reads notes only when timers or confirmed
    /// memberships changed.
    private func refreshSessionEntries(retained timerIDs: Set<UUID>) {
        let memberships = sessions.confirmed.count
        if let inputs = sessionEntryInputs, inputs == (timerIDs, memberships) { return }
        sessionEntryInputs = (timerIDs, memberships)
        reloadSessionEntries()
    }

    private func reloadSessionEntries() {
        guard let timerIDs = sessionEntryInputs?.timerIDs else { return }
        let entries = sessions.sessionsWithoutTimers(retained: timerIDs).compactMap { session in
            let noteText: String?
            do {
                guard let note = try noteStore.loadNote(for: session.sessionID) else {
                    return ShootingSessionHistoryEntry?.none
                }
                noteText = note.text
            } catch {
                noteText = nil
            }
            return ShootingSessionHistoryEntry(
                sessionID: session.sessionID,
                title: sessions.title(for: session.sessionID),
                createdAt: session.createdAt,
                noteText: noteText
            )
        }
        if entries != sessionEntries { sessionEntries = entries }
    }

    public func retrySessionAssignments() { syncTimers(with: timerManager.timers) }

    public func pauseTimer(id: UUID) {
        finishChange(timerManager.pause(id: id))
    }

    public func resumeTimer(id: UUID) {
        finishChange(timerManager.resume(id: id))
    }

    /// Cancels a running or paused timer, keeping it as a terminal
    /// canceled record. Unlike `removeTimer`, the metadata entry is
    /// preserved so the canceled record retains its identity and can
    /// be relaunched via the clone path.
    public func cancelTimer(id: UUID) {
        finishChange(timerManager.cancel(id: id))
    }

    public func removeTimer(id: UUID) {
        guard finishChange(timerManager.remove(id: id)) else { return }
        timerMetadata.removeValue(forKey: id)
        persistTimerMetadata()
    }

    public func clearCompletedTimers() {
        let completedIDs = Set(
            timers
                .filter { $0.status == .completed }
                .map(\.id)
        )
        guard finishChange(timerManager.removeCompletedTimers()) else { return }
        completedIDs.forEach { id in
            timerMetadata.removeValue(forKey: id)
        }
        persistTimerMetadata()
    }

    public func reconcileTimersAfterAppBecomesActive() {
        timerManager.reconcile(now: nil)
    }

    // MARK: - Display helpers

    public var runningTimerCount: Int {
        timers.filter { $0.status == .running }.count
    }

    public func compactCompletedRelativeTimeText(
        for completionDate: Date?,
        relativeTo referenceDate: Date
    ) -> String {
        guard let completionDate else {
            return "--"
        }

        return completedRelativeTimeFormatter.compactString(
            from: completionDate,
            relativeTo: referenceDate
        )
    }

    public func relativeCompletedText(
        from completionDate: Date,
        relativeTo referenceDate: Date
    ) -> String {
        completedRelativeTimeFormatter.string(
            from: completionDate,
            relativeTo: referenceDate
        )
    }

    // MARK: - Persistence + sync

    private func restorePersistedTimerMetadata() {
        guard let snapshot = metadataPersistenceStore.loadSnapshot() else {
            return
        }

        nextTimerOrder = max(1, snapshot.nextTimerOrder)
        timerMetadata = Dictionary(
            uniqueKeysWithValues: snapshot.timers.map { entry -> (UUID, TimerMetadataEntry) in
                let cameraSlot: CameraSlotIdentity? = {
                    guard let raw = entry.cameraSlotIDRaw,
                          let slotID = CameraSlotID(rawValue: raw) else {
                        return nil
                    }
                    return CameraSlotIdentity(
                        id: slotID,
                        displayName: entry.cameraSlotDisplayName
                    )
                }()
                let exposureSource = entry.exposureSourceRaw
                    .flatMap { ExposureTimerSource(rawValue: $0) }
                return (
                    entry.id,
                    TimerMetadataEntry(
                        order: entry.order,
                        name: entry.name,
                        basisSummary: entry.basisSummary,
                        cameraSlot: cameraSlot,
                        filmDisplayName: entry.filmDisplayName,
                        filmProfileQualifier: entry.filmProfileQualifier,
                        exposureSource: exposureSource,
                        isOutsideManufacturerGuidance: entry.isOutsideManufacturerGuidance ?? false,
                        customProfileSummary: entry.customProfileSummary,
                        selectedModelLabel: entry.selectedModelLabel,
                        ndStops: entry.ndStops,
                        baseShutterSeconds: entry.baseShutterSeconds,
                        adjustedShutterSeconds: entry.adjustedShutterSeconds,
                        filterSummary: entry.filterSummary,
                        filterReferenceText: entry.filterReferenceText,
                        sessionActivity: entry.sessionActivity
                    )
                )
            }
        )
    }

    private func persistTimerMetadata() {
        guard !timerMetadata.isEmpty else {
            metadataPersistenceStore.clearSnapshot()
            return
        }

        metadataPersistenceStore.saveSnapshot(metadataSnapshot(nextOrder: nextTimerOrder))
    }

    private func metadataSnapshot(nextOrder: Int) -> PersistentTimerMetadataCollection {
        PersistentTimerMetadataCollection(
            nextTimerOrder: nextOrder,
            timers: timerMetadata
                .map { id, metadata in
                    PersistentTimerMetadataSnapshot(
                        id: id,
                        order: metadata.order,
                        name: metadata.name,
                        basisSummary: metadata.basisSummary,
                        cameraSlotIDRaw: metadata.cameraSlot?.id.rawValue,
                        cameraSlotDisplayName: metadata.cameraSlot?.displayName,
                        filmDisplayName: metadata.filmDisplayName,
                        filmProfileQualifier: metadata.filmProfileQualifier,
                        exposureSourceRaw: metadata.exposureSource?.rawValue,
                        isOutsideManufacturerGuidance: metadata.isOutsideManufacturerGuidance
                            ? true
                            : nil,
                        customProfileSummary: metadata.customProfileSummary,
                        selectedModelLabel: metadata.selectedModelLabel,
                        ndStops: metadata.ndStops,
                        baseShutterSeconds: metadata.baseShutterSeconds,
                        adjustedShutterSeconds: metadata.adjustedShutterSeconds,
                        filterSummary: metadata.filterSummary,
                        filterReferenceText: metadata.filterReferenceText,
                        sessionActivity: metadata.sessionActivity
                    )
                }
                .sorted { lhs, rhs in
                    if lhs.order != rhs.order {
                        return lhs.order < rhs.order
                    }

                    return lhs.id.uuidString < rhs.id.uuidString
                }
        )

    }

    private func syncTimers(with states: [TimerState]) {
        let validIDs = Set(states.map(\.id))
        let originalCount = timerMetadata.count
        timerMetadata = timerMetadata.filter { validIDs.contains($0.key) }
        if timerMetadata.count != originalCount {
            persistTimerMetadata()
        }
        let referenceDate = timerManager.currentDate
        for state in states {
            if let activity = timerMetadata[state.id]?.sessionActivity,
               activity.startedAt != state.startDate {
                timerMetadata[state.id]?.sessionActivity = .init(startedAt: state.startDate, policy: activity.policy)
            }
        }
        // Off assigns nothing and reads no notes; the activities already
        // recorded stay in the metadata for when it is on again.
        if isShootingSessionEnabled {
            sessions.reconcile(activities: states.compactMap { state in
                guard let metadata = timerMetadata[state.id], let activity = metadata.sessionActivity else { return nil }
                return (state.id, metadata.order, activity)
            })

            refreshSessionEntries(retained: Set(states.map(\.id)))
        }

        timers = states
            .map { state in
                let metadata = timerMetadata[state.id]
                return RunningTimerItem(
                    id: state.id,
                    order: metadata?.order ?? 0,
                    name: metadata?.name ?? defaultName(state.duration),
                    basisSummary: metadata?.basisSummary ?? "Manual timer",
                    duration: state.duration,
                    startDate: state.startDate,
                    endDate: state.endDate,
                    pausedRemainingTime: state.pausedRemainingTime,
                    pausedAt: state.pausedAt,
                    status: state.status,
                    referenceDate: referenceDate,
                    cameraSlot: metadata?.cameraSlot,
                    filmDisplayName: metadata?.filmDisplayName,
                    filmProfileQualifier: metadata?.filmProfileQualifier,
                    exposureSource: metadata?.exposureSource,
                    isOutsideManufacturerGuidance: metadata?.isOutsideManufacturerGuidance ?? false,
                    customProfileSummary: metadata?.customProfileSummary,
                    selectedModelLabel: metadata?.selectedModelLabel,
                    ndStops: metadata?.ndStops,
                    baseShutterSeconds: metadata?.baseShutterSeconds,
                    adjustedShutterSeconds: metadata?.adjustedShutterSeconds,
                    filterSummary: metadata?.filterSummary,
                    filterReferenceText: metadata?.filterReferenceText,
                    canceledRemainingTime: state.remainingAtCancel,
                    cancellationReason: state.cancellationReason
                )
            }
            .sorted(by: TimerWorkspaceOrdering.areInPresentationOrder(lhs:rhs:))

        scheduleTerminalTimeContextRefreshIfNeeded()
    }

    /// Earliest next display boundary across the terminal (completed +
    /// canceled) history rows, or `nil` when no visible relative label
    /// will change. Drives the one-shot refresh so visible history copy
    /// advances from `just now` to `1 min ago` while the sheet stays
    /// open — covering canceled rows as well as completed ones.
    func nextTerminalTimeContextRefreshDate(relativeTo referenceDate: Date) -> Date? {
        timers
            .compactMap(\.terminalAt)
            .compactMap {
                completedRelativeTimeFormatter.nextRefreshDate(
                    from: $0,
                    relativeTo: referenceDate
                )
            }
            .min()
    }

    private func scheduleTerminalTimeContextRefreshIfNeeded() {
        completedTimeContextRefreshTimer?.invalidate()
        completedTimeContextRefreshTimer = nil

        // While a timer is running the RunLoop tick path already
        // republishes with a fresh reference date every tick, so the
        // dedicated one-shot is only needed once all timers are terminal.
        guard !timers.contains(where: { $0.status == .running || $0.status == .paused }) else {
            return
        }

        let referenceDate = timerManager.currentDate
        guard let nextRefreshDate = nextTerminalTimeContextRefreshDate(
            relativeTo: referenceDate
        ) else {
            return
        }

        let refreshTimer = Timer(
            fire: nextRefreshDate,
            interval: 0,
            repeats: false
        ) { [weak self] _ in
            guard let self else {
                return
            }

            MainActor.assumeIsolated { self.syncTimers(with: self.timerManager.timers) }
        }

        completedTimeContextRefreshTimer = refreshTimer
        RunLoop.main.add(refreshTimer, forMode: .common)
    }

    deinit {
        completedTimeContextRefreshTimer?.invalidate()
    }
}

/// Why a timer did not start or change, as shown in one alert (TIMER-SAVE-002).
public struct TimerFailureNotice: Equatable {
    public let title: String
    public let message: String

    static func start(_ result: TimerSnapshotSaveResult) -> Self {
        .init(title: String(localized: "Timer could not start"), message: reason(result))
    }

    static func change(_ result: TimerSnapshotSaveResult) -> Self {
        .init(title: String(localized: "Timer not changed"), message: reason(result))
    }

    private static func reason(_ result: TimerSnapshotSaveResult) -> String {
        result == .outOfSpace
            ? String(localized: "There is not enough storage space. Free up space and try again.")
            : String(localized: "It could not be saved. Try again.")
    }
}

private struct TimerMetadataEntry {
    var sessionActivity: ShootingSessionActivity?
    let order: Int
    let name: String
    let basisSummary: String
    let cameraSlot: CameraSlotIdentity?
    let filmDisplayName: String?
    let filmProfileQualifier: String?
    let exposureSource: ExposureTimerSource?
    let isOutsideManufacturerGuidance: Bool
    let customProfileSummary: String?
    let selectedModelLabel: String?
    let ndStops: Double?
    let baseShutterSeconds: TimeInterval?
    let adjustedShutterSeconds: TimeInterval?
    let filterSummary: [FilterSummaryEntry]?
    let filterReferenceText: String?

    init(
        order: Int,
        name: String,
        basisSummary: String,
        cameraSlot: CameraSlotIdentity? = nil,
        filmDisplayName: String? = nil,
        filmProfileQualifier: String? = nil,
        exposureSource: ExposureTimerSource? = nil,
        isOutsideManufacturerGuidance: Bool = false,
        customProfileSummary: String? = nil,
        selectedModelLabel: String? = nil,
        ndStops: Double? = nil,
        baseShutterSeconds: TimeInterval? = nil,
        adjustedShutterSeconds: TimeInterval? = nil,
        filterSummary: [FilterSummaryEntry]? = nil,
        filterReferenceText: String? = nil,
        sessionActivity: ShootingSessionActivity? = nil
    ) {
        self.sessionActivity = sessionActivity
        self.order = order
        self.name = name
        self.basisSummary = basisSummary
        self.cameraSlot = cameraSlot
        self.filmDisplayName = filmDisplayName
        self.filmProfileQualifier = filmProfileQualifier
        self.exposureSource = exposureSource
        self.isOutsideManufacturerGuidance = isOutsideManufacturerGuidance
        self.customProfileSummary = customProfileSummary
        self.selectedModelLabel = selectedModelLabel
        self.ndStops = ndStops
        self.baseShutterSeconds = baseShutterSeconds
        self.adjustedShutterSeconds = adjustedShutterSeconds
        self.filterSummary = filterSummary
        self.filterReferenceText = filterReferenceText
    }
}
