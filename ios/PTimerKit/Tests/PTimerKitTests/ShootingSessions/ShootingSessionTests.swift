// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerCore
@testable import PTimerKit

final class ShootingSessionTests: XCTestCase {
    private let epoch = Date(timeIntervalSince1970: 1_800_000_000)

    func testConnectionBoundaryB01() {
        for (gap, expected) in [(3599.999, true), (3600, true), (3600.001, false)] {
            XCTAssertEqual(ShootingSessionPolicy.normal.connects(
                start: epoch + gap, firstStart: epoch, latestStart: epoch
            ), expected)
        }
    }

    func testAdmissionSpanBoundaryB02() {
        for (span, expected) in [(28799.999, true), (28800, false), (28800.001, false)] {
            XCTAssertEqual(ShootingSessionPolicy.normal.connects(
                start: epoch + span, firstStart: epoch, latestStart: epoch + 27000
            ), expected)
        }
    }

    @MainActor
    func testSimultaneousInputPermutationB03() {
        let a = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let b = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let activity = ShootingSessionActivity(startedAt: epoch, policy: .normal)
        let first = ShootingSessionLedger(store: NoOpShootingSessionStore())
        let second = ShootingSessionLedger(store: NoOpShootingSessionStore())
        first.reconcile(activities: [(a, 1, activity), (b, 2, activity)])
        second.reconcile(activities: [(b, 2, activity), (a, 1, activity)])
        XCTAssertEqual(first.confirmed, second.confirmed)
        XCTAssertEqual(first.membership(for: a)?.sessionID, first.membership(for: b)?.sessionID)
    }

    @MainActor
    func testAlternatingStartsB04() throws {
        let rig = SessionRig()
        let a = try rig.start(at: 0)
        let b = try rig.start(at: 3000)
        let c = try rig.start(at: 6000)
        XCTAssertEqual(rig.session(a), rig.session(b))
        XCTAssertEqual(rig.session(a), rig.session(c))
    }

    @MainActor
    func testCompletionDoesNotRenewActivityB05() throws {
        let rig = SessionRig()
        let a = try rig.start(at: 0, duration: 7140)
        rig.clock.now = rig.epoch + 7200
        rig.manager.tick()
        let b = try rig.start(at: 7200)
        XCTAssertNotEqual(rig.session(a), rig.session(b))
    }

    func testMidnightAndClockReversalB06B07() {
        XCTAssertTrue(ShootingSessionPolicy.normal.connects(start: epoch + 1200, firstStart: epoch, latestStart: epoch))
        XCTAssertFalse(ShootingSessionPolicy.normal.connects(start: epoch - 60, firstStart: epoch, latestStart: epoch))
    }

    @MainActor
    func testSeventySecondsInEachModeB16A() throws {
        for shortened in [false, true] {
            let rig = SessionRig()
            rig.model.shortenedSessionIntervals = shortened
            let a = try rig.start(at: 0)
            let b = try rig.start(at: 70)
            XCTAssertEqual(rig.session(a) == rig.session(b), !shortened)
        }
    }

    @MainActor
    func testDebugMaximumSpan479And480B16B() throws {
        for shortened in [false, true] {
            for end in [479.0, 480.0] {
                let rig = SessionRig()
                rig.model.shortenedSessionIntervals = shortened
                let a = try rig.start(at: 0)
                for time in stride(from: 50.0, through: 450.0, by: 50) {
                    let id = try rig.start(at: time)
                    XCTAssertEqual(rig.session(a), rig.session(id))
                }
                let last = try rig.start(at: end)
                XCTAssertEqual(rig.session(a) == rig.session(last), !shortened || end < 480)
                XCTAssertEqual(rig.session(a), a)
            }
        }
    }

    @MainActor
    func testModeSwitchAndRelaunchKeepEachSessionIDB16C() throws {
        for shortened in [false, true] {
            let disk = SessionDisk()
            let rig = SessionRig(disk: disk)
            rig.model.shortenedSessionIntervals = shortened
            let a = try rig.start(at: 0)
            let b = try rig.start(at: 70)
            let before = [a: try XCTUnwrap(rig.session(a)), b: try XCTUnwrap(rig.session(b))]
            XCTAssertEqual(before[a] == before[b], !shortened)
            rig.model.shortenedSessionIntervals.toggle()
            XCTAssertEqual(rig.session(a), before[a])
            XCTAssertEqual(rig.session(b), before[b])
            let restored = SessionRig(disk: disk, now: rig.epoch + 75)
            XCTAssertEqual(restored.session(a), before[a])
            XCTAssertEqual(restored.session(b), before[b])
            XCTAssertEqual(Set(restored.manager.timers.map(\.id)), Set([a, b]))
        }
    }

    @MainActor
    func testModeSwitchPreservesPauseBoundaryB16D() throws {
        for shortened in [false, true] {
            let rig = SessionRig()
            rig.model.shortenedSessionIntervals = shortened
            let a = try rig.start(at: 0, duration: 300)
            let session = try XCTUnwrap(rig.session(a))
            rig.clock.now = rig.epoch + 10
            rig.manager.pause(id: a)
            rig.clock.now = rig.epoch + 20
            rig.model.shortenedSessionIntervals.toggle()
            rig.clock.now = rig.epoch + 129.999
            rig.manager.tick()
            XCTAssertEqual(rig.manager.timers.first?.status, .paused)
            XCTAssertEqual(rig.manager.timers.first?.pausedRemainingTime, 290)
            XCTAssertEqual(rig.session(a), session)
            rig.clock.now = rig.epoch + 130
            rig.manager.tick()
            XCTAssertEqual(rig.manager.timers.first?.status, .canceled)
            XCTAssertEqual(rig.manager.timers.first?.endDate, rig.epoch + 130)
            XCTAssertEqual(rig.manager.timers.first?.remainingAtCancel, 290)
            XCTAssertEqual(rig.manager.timers.first?.id, a)
            XCTAssertEqual(rig.session(a), session)
        }
    }

    @MainActor
    func testLongTimerDoesNotImposeDurationExceptionB17() throws {
        let rig = SessionRig()
        let a = try rig.start(at: 0, duration: 25 * 3600)
        let b = try rig.start(at: 3000)
        XCTAssertEqual(rig.session(a), rig.session(b))
        XCTAssertEqual(rig.manager.timers.first(where: { $0.id == a })?.status, .running)
    }

    @MainActor
    func testCancellationTimeDoesNotRenewActivityB18() throws {
        let rig = SessionRig()
        let a = try rig.start(at: 0, duration: 7200)
        let session = try XCTUnwrap(rig.session(a))
        rig.clock.now = rig.epoch + 3540
        rig.manager.pause(id: a)
        rig.clock.now = rig.epoch + 3660
        rig.manager.tick()
        let b = try rig.start(at: 3900)
        XCTAssertEqual(rig.manager.timers.first(where: { $0.id == a })?.endDate, rig.epoch + 3660)
        XCTAssertEqual(rig.session(a), session)
        XCTAssertNotEqual(rig.session(b), session)
    }

    @MainActor
    func testOvernightPausedRestoreKeepsOriginalSessionB18() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        let a = try rig.start(at: 0, duration: 300)
        rig.clock.now = rig.epoch + 60
        rig.manager.pause(id: a)
        let session = try XCTUnwrap(rig.session(a))
        let restored = SessionRig(disk: disk, now: rig.epoch + 90000)
        let b = try restored.start(at: 90000)
        XCTAssertEqual(restored.manager.timers.first(where: { $0.id == a })?.endDate, rig.epoch + 180)
        XCTAssertEqual(restored.manager.timers.first(where: { $0.id == a })?.remainingAtCancel, 240)
        XCTAssertEqual(restored.session(a), session)
        XCTAssertNotEqual(restored.session(b), session)
    }

    @MainActor
    func testResumeDoesNotRenewActivityB20() throws {
        let rig = SessionRig()
        let a = try rig.start(at: 0, duration: 7200)
        rig.clock.now = rig.epoch + 3480
        rig.manager.pause(id: a)
        rig.clock.now = rig.epoch + 3540
        rig.manager.resume(id: a)
        let b = try rig.start(at: 3660)
        XCTAssertNotEqual(rig.session(a), rig.session(b))
    }

    @MainActor
    func testAssignmentFailuresCountRetainedStartsThenRetryWithoutDuplicatesF01F02() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        disk.failAssignments = true
        let a = try rig.start(at: 0)
        let b = try rig.start(at: 1800)
        XCTAssertNil(rig.session(a))
        XCTAssertNil(rig.session(b))
        XCTAssertTrue(rig.model.sessions.hasPendingAssignments)
        for _ in 0..<3 { rig.model.retrySessionAssignments() }
        disk.failAssignments = false
        for _ in 0..<3 { rig.model.retrySessionAssignments() }
        XCTAssertEqual(rig.session(a), rig.session(b))
        XCTAssertNotNil(rig.session(a))
        XCTAssertEqual(Set(rig.manager.timers.map(\.id)), Set([a, b]))
    }

    @MainActor
    func testInterruptedAssignmentRecoversOriginalActivityF03F04() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        disk.failAssignments = true
        let a = try rig.start(at: 0)
        let b = try rig.start(at: 1800)
        disk.failAssignments = false
        let restored = SessionRig(disk: disk, now: rig.epoch + 1900)
        XCTAssertEqual(restored.session(a), restored.session(b))
        let again = SessionRig(disk: disk, now: rig.epoch + 1900)
        XCTAssertEqual(again.session(a), restored.session(a))
        XCTAssertEqual(again.manager.timers.count, 2)
    }

    @MainActor
    func testConfirmedRecordSaveFailureDoesNotStartOrCancelPausedTimersF09() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        let a = try rig.start(at: 0, duration: 600)
        rig.clock.now = rig.epoch + 10
        rig.manager.pause(id: a)
        let session = rig.session(a)
        disk.failTimerStarts = true
        XCTAssertNil(rig.model.startTimer(duration: 60, name: "Failed", basisSummary: ""))
        XCTAssertEqual(rig.manager.timers.count, 1)
        XCTAssertEqual(rig.manager.timers.first?.status, .paused)
        XCTAssertEqual(rig.session(a), session)
        XCTAssertNotNil(rig.model.failureNotice)
        disk.failTimerStarts = false
        let b = try rig.start(at: 4000)
        XCTAssertNotEqual(rig.session(b), session)
    }

    @MainActor
    func testUnknownRetainedWriteIsResolvedWithoutDuplicateStart() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        disk.uncertainTimerStart = true
        let a = try rig.start(at: 0)
        XCTAssertEqual(rig.manager.timers.map(\.id), [a])
        let restored = SessionRig(disk: disk)
        XCTAssertEqual(restored.manager.timers.map(\.id), [a])
    }

    @MainActor
    func testDeletionDoesNotRewindBoundaryB13() throws {
        let rig = SessionRig()
        let a = try rig.start(at: 0)
        let b = try rig.start(at: 3000)
        rig.model.removeTimer(id: b)
        let c = try rig.start(at: 6000)
        XCTAssertEqual(rig.session(a), rig.session(c))
    }
    @MainActor
    func testHistoryInterleavingAndSessionProjectionB19() throws {
        let rig = SessionRig()
        let a = try rig.start(at: 0, duration: 10800)
        let b = try rig.start(at: 7200, duration: 60)
        let c = try rig.start(at: 8400, duration: 3600)
        rig.clock.now = rig.epoch + 12001
        rig.manager.tick()
        XCTAssertEqual(rig.model.timers.map(\.id), [c, a, b])
        let snapshot = BottomSheetWorkspaceSnapshot.make(
            from: rig.model.timers,
            ndNotationMode: .stops, timeContext: { _ in nil }, compactCompletedSupplementaryText: { _ in nil }
        )
        let session = try XCTUnwrap(rig.session(b))
        XCTAssertEqual(rig.model.sessions.sections(for: session, from: snapshot).flatMap(\.items).map(\.id), [c, b])
        XCTAssertEqual(rig.model.timers.map(\.id), [c, a, b])
    }

    func testEqualStartAndTerminalTimesHaveStableHistoryOrderB03() {
        let a = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let b = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        for equalOrder in [false, true] {
            let items = [(a, equalOrder ? 2 : 1), (b, 2)].map { id, order in
                RunningTimerItem(id: id, order: order, name: "Timer", basisSummary: "", duration: 60,
                                 startDate: epoch, endDate: epoch + 60, pausedRemainingTime: nil,
                                 pausedAt: nil, status: .completed, referenceDate: epoch + 61)
            }
            let expected = equalOrder ? [a, b] : [b, a]
            XCTAssertEqual(TimerWorkspaceOrdering.sort(items).map(\.id), expected)
            XCTAssertEqual(TimerWorkspaceOrdering.sort(Array(items.reversed())).map(\.id), expected)
        }
    }

    @MainActor
    func testInvalidStartDoesNotCancelPausedOrRenewSessionB09() throws {
        let rig = SessionRig()
        let a = try rig.start(at: 0, duration: 600)
        let running = try rig.start(at: 1, duration: 9000)
        rig.manager.pause(id: a)
        XCTAssertNil(rig.model.startTimer(duration: .nan, name: "Invalid", basisSummary: ""))
        XCTAssertEqual(rig.manager.timers.first(where: { $0.id == a })?.status, .paused)
        let next = try rig.start(at: 4000)
        XCTAssertEqual(rig.manager.timers.first(where: { $0.id == a })?.status, .canceled)
        XCTAssertEqual(rig.manager.timers.first(where: { $0.id == running })?.status, .running)
        XCTAssertNotEqual(rig.session(next), rig.session(a))
        XCTAssertEqual(rig.manager.timers.count, 3)
    }

    @MainActor
    func testRepeatAssignsFreshActivityB10() throws {
        let rig = SessionRig()
        let a = try rig.start(at: 0)
        rig.clock.now = rig.epoch + 4000
        rig.manager.tick()
        let source = try XCTUnwrap(rig.model.timers.first)
        let b = try XCTUnwrap(rig.model.startTimer(cloning: source))
        XCTAssertNotEqual(a, b)
        XCTAssertNotEqual(rig.session(a), rig.session(b))
        XCTAssertEqual(rig.model.timers.first(where: { $0.id == a })?.status, .completed)
    }

    @MainActor
    func testSessionReadFailureDoesNotOverwriteAndCanRetryF05F06() {
        let store = DelayedSessionStore()
        let a = UUID()
        let activity = ShootingSessionActivity(startedAt: epoch, policy: .normal)
        let model = ShootingSessionLedger(store: store)
        model.reconcile(activities: [(a, 1, activity)])
        XCTAssertEqual(store.writes, 0)
        XCTAssertNil(model.membership(for: a))
        store.readFails = false
        model.reconcile(activities: [(a, 1, activity)])
        XCTAssertEqual(model.membership(for: a)?.sessionID, a)
        XCTAssertEqual(store.writes, 1)
        model.reconcile(activities: [(a, 1, activity)])
        XCTAssertEqual(store.writes, 1)
    }

    @MainActor
    func testMalformedMembershipDoesNotDropOtherRecordsF07() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        let a = try rig.start(at: 0)
        let b = try rig.start(at: 20)
        try disk.editSessions { root in
            var members = root["memberships"] as? [[String: Any]] ?? []
            members.append(["timerID": "invalid"])
            root["memberships"] = members
        }
        let restored = SessionRig(disk: disk, now: rig.epoch + 30)
        XCTAssertEqual(restored.manager.timers.count, 2)
        XCTAssertEqual(restored.session(a), rig.session(a))
        XCTAssertEqual(restored.session(b), rig.session(b))
    }

    @MainActor
    func testUnsupportedSessionPayloadDoesNotEraseTimerRecordsF05() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        let a = try rig.start(at: 0)
        try disk.editSessions { $0["schemaVersion"] = 99 }
        let badSessions = try XCTUnwrap(disk.sessionData())
        let restored = SessionRig(disk: disk, now: rig.epoch + 10)
        restored.model.retrySessionAssignments()
        XCTAssertEqual(restored.manager.timers.map(\.id), [a])
        XCTAssertEqual(disk.sessionData(), badSessions)
        XCTAssertNil(restored.session(a))
    }

    @MainActor
    func testMalformedSessionComponentKeepsReadableTimersAndRawQuarantine() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        let a = try rig.start(at: 0)
        var root = try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(disk.data)) as? [String: Any])
        root["sessions"] = "not base64"
        root.removeValue(forKey: "schemaVersion")
        let raw = try JSONSerialization.data(withJSONObject: root)
        disk.data = raw
        var quarantined: Data?
        let repository = TimerRecordRepository(read: { disk.data }, write: disk.write, quarantine: { quarantined = $0 })
        let manager = RuntimeBackedTimerManaging(dateProvider: { self.epoch + 20 }, persistenceStore: TimerRecordRuntimeStore(repository: repository))
        let workspace = TimerWorkspaceModel(timerManager: manager, metadataPersistenceStore: TimerRecordMetadataStore(repository: repository), defaultName: { _ in "Timer" }, sessionStore: repository)
        XCTAssertEqual(workspace.timers.map(\.id), [a])
        XCTAssertNil(workspace.sessions.membership(for: a))
        XCTAssertEqual(quarantined, raw)
    }

    @MainActor
    func testLegacyRecordsMigrateWithoutRetrospectiveAssignmentF08() throws {
        let disk = SessionDisk()
        let id = UUID()
        let state = TimerState(id: id, duration: 60, startDate: epoch, endDate: epoch + 60,
                               pausedRemainingTime: nil, pausedAt: nil, status: .completed)
        let repository = TimerRecordRepository(
            read: { disk.data }, write: disk.write,
            legacyTimers: .init(timers: [state]),
            legacyMetadata: .init(nextTimerOrder: 2, timers: [
                .init(id: id, order: 1, name: "Legacy", basisSummary: "Legacy context")
            ])
        )
        let manager = RuntimeBackedTimerManaging(dateProvider: { self.epoch + 120 }, persistenceStore: TimerRecordRuntimeStore(repository: repository))
        let workspace = TimerWorkspaceModel(timerManager: manager, metadataPersistenceStore: TimerRecordMetadataStore(repository: repository), defaultName: { _ in "Timer" }, sessionStore: repository)
        XCTAssertEqual(workspace.timers.first?.name, "Legacy")
        XCTAssertNil(workspace.sessions.membership(for: id))
        let restored = SessionRig(disk: disk, now: epoch + 150)
        XCTAssertEqual(restored.manager.timers.map(\.id), [id])
        XCTAssertNil(restored.session(id))
    }

}

private final class SessionClock {
    var now: Date
    /// How far each reading moves the clock, as a real one does.
    var step: TimeInterval = 0
    init(_ now: Date) { self.now = now }
    func read() -> Date {
        now += step
        return now
    }
}

private final class SessionDisk {
    var data: Data?
    var failAssignments = false
    var failTimerStarts = false
    var uncertainTimerStart = false
    var blockVerificationOnUncertainWrite = false
    var readFails = false
    /// The answer to every write, none of which is kept.
    var failWrites: TimerSnapshotSaveResult?
    var timerStartFailure = TimerSnapshotSaveResult.failed
    var uncertainNextWrite = false

    func read() throws -> Data? {
        if readFails { throw NSError(domain: "SessionDisk", code: 1) }
        return data
    }

    func write(_ candidate: Data) -> TimerSnapshotSaveResult {
        if let failWrites { return failWrites }
        let old = (data.flatMap { try? JSONSerialization.jsonObject(with: $0) }) as? [String: Any] ?? [:]
        let new = (try? JSONSerialization.jsonObject(with: candidate)) as? [String: Any] ?? [:]
        if failAssignments, (old["sessions"] as? String) != (new["sessions"] as? String) { return .failed }
        let oldTimers = timerCount(old["timers"] as? String)
        let newTimers = timerCount(new["timers"] as? String)
        if failTimerStarts, newTimers > oldTimers { return timerStartFailure }
        let isUncertain = uncertainNextWrite || (uncertainTimerStart && newTimers > oldTimers)
        data = candidate
        if isUncertain {
            uncertainNextWrite = false
            uncertainTimerStart = false
            readFails = blockVerificationOnUncertainWrite
            return .uncertain
        }
        return .saved
    }

    func sessionData() -> Data? {
        let root = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        return (root?["sessions"] as? String).flatMap { Data(base64Encoded: $0) }
    }

    func editSessions(_ update: (inout [String: Any]) -> Void) throws {
        let retained = try XCTUnwrap(data)
        var archive = try XCTUnwrap(try JSONSerialization.jsonObject(with: retained) as? [String: Any])
        let sessionBytes = try XCTUnwrap(sessionData())
        var sessions = try XCTUnwrap(try JSONSerialization.jsonObject(with: sessionBytes) as? [String: Any])
        update(&sessions)
        archive["sessions"] = try JSONSerialization.data(withJSONObject: sessions).base64EncodedString()
        data = try JSONSerialization.data(withJSONObject: archive)
    }

    private func timerCount(_ value: String?) -> Int {
        guard let value, let data = Data(base64Encoded: value) else { return 0 }
        return PersistentTimerCollectionSnapshot.decode(from: data).snapshot.timers.count
    }
}

@MainActor
private final class SessionRig {
    let epoch = Date(timeIntervalSince1970: 1_800_000_000)
    let clock: SessionClock
    let manager: RuntimeBackedTimerManaging
    let model: TimerWorkspaceModel
    let notifications = SessionNotificationSpy()

    init(disk: SessionDisk = SessionDisk(), now: Date? = nil, sessionsEnabled: Bool = true) {
        clock = SessionClock(now ?? epoch)
        let clock = clock
        let repository = TimerRecordRepository(read: disk.read, write: disk.write)
        manager = RuntimeBackedTimerManaging(
            dateProvider: clock.read, completionNotificationScheduler: notifications,
            persistenceStore: TimerRecordRuntimeStore(repository: repository)
        )
        model = TimerWorkspaceModel(
            timerManager: manager, metadataPersistenceStore: TimerRecordMetadataStore(repository: repository),
            defaultName: { _ in "Timer" }, sessionStore: repository,
            isShootingSessionEnabled: sessionsEnabled
        )
    }

    func start(at seconds: TimeInterval, duration: TimeInterval = 2) throws -> UUID {
        clock.now = epoch + seconds
        manager.tick()
        return try XCTUnwrap(model.startTimer(duration: duration, name: "Timer", basisSummary: ""))
    }

    func timer(_ id: UUID) -> TimerState? { manager.timers.first { $0.id == id } }

    func session(_ timer: UUID) -> UUID? { model.sessions.membership(for: timer)?.sessionID }
}

private final class SessionNotificationSpy: TimerCompletionNotificationScheduling {
    var scheduled: [UUID] = []
    var canceled: [UUID] = []
    func requestAuthorizationIfNeeded() {}
    func scheduleCompletionNotification(for timer: TimerState) { scheduled.append(timer.id) }
    func cancelCompletionNotification(forTimerID timerID: UUID) { canceled.append(timerID) }
}

private final class DelayedSessionStore: ShootingSessionStoring {
    var readFails = true
    var writes = 0
    var stored = PersistentShootingSessions()
    func loadSessions() -> ShootingSessionLoadResult { readFails ? .failed : .loaded(stored) }
    func saveSessions(_ snapshot: PersistentShootingSessions) -> Bool {
        writes += 1
        stored = snapshot
        return true
    }
}

/// The capability off, as in a release build (SESSION-AVAIL).
extension ShootingSessionTests {
    @MainActor
    func testSessionsOffStartsAddNothingAndPendingResumesWhenOn() throws {
        let disk = SessionDisk()
        let on = SessionRig(disk: disk)
        let a = try on.start(at: 0, duration: 7200)
        let sessionA = try XCTUnwrap(on.session(a))
        disk.failAssignments = true
        let b = try on.start(at: 1800, duration: 7200)
        XCTAssertNil(on.session(b))
        disk.failAssignments = false
        let stored = try XCTUnwrap(disk.sessionData())

        let off = SessionRig(disk: disk, now: on.epoch + 1900, sessionsEnabled: false)
        let c = try off.start(at: 2000, duration: 7200)
        let source = try XCTUnwrap(off.model.timers.first { $0.id == c })
        off.clock.now = off.epoch + 2100
        let d = try XCTUnwrap(off.model.startTimer(cloning: source))
        off.model.retrySessionAssignments()
        XCTAssertEqual(disk.sessionData(), stored, "Off writes no session data.")
        XCTAssertFalse(off.model.showsHistoryCard)
        XCTAssertTrue(off.model.sessionEntries.isEmpty)
        XCTAssertEqual(Set(off.manager.timers.map(\.id)), Set([a, b, c, d]))

        let again = SessionRig(disk: disk, now: on.epoch + 2200)
        XCTAssertEqual(again.session(a), sessionA)
        XCTAssertEqual(again.session(b), sessionA, "The assignment left unfinished resumes.")
        XCTAssertNil(again.session(c))
        XCTAssertNil(again.session(d))
        XCTAssertFalse(again.model.sessions.hasPendingAssignments, "Timers started while off are not activity.")
        XCTAssertEqual(again.model.sessionLabel(for: c), String(localized: "Unassigned"))
        XCTAssertEqual(again.model.sessionLabel(for: d), String(localized: "Unassigned"))
    }

    @MainActor
    func testSessionsOffKeepsPauseDeadlineAndHistoryOrder() throws {
        let rig = SessionRig(sessionsEnabled: false)
        let a = try rig.start(at: 0, duration: 300)
        rig.clock.now = rig.epoch + 10
        rig.model.pauseTimer(id: a)
        rig.clock.now = rig.epoch + 129.999
        rig.manager.tick()
        XCTAssertEqual(rig.manager.timers.first?.status, .paused)
        rig.clock.now = rig.epoch + 130
        rig.manager.tick()
        XCTAssertEqual(rig.manager.timers.first?.status, .canceled)
        XCTAssertEqual(rig.manager.timers.first?.endDate, rig.epoch + 130)

        let b = try rig.start(at: 200, duration: 300)
        rig.clock.now = rig.epoch + 210
        rig.model.pauseTimer(id: b)
        let c = try rig.start(at: 220, duration: 300)
        XCTAssertEqual(rig.model.timers.first { $0.id == b }?.status, .canceled)
        XCTAssertEqual(rig.model.timers.first { $0.id == c }?.status, .running)
        XCTAssertEqual(rig.model.timers.map(\.id), [c, b, a], "History is newest ended first.")
    }

    @MainActor
    func testSessionsOffStillReportsStartSaveFailure() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk, sessionsEnabled: false)
        disk.failTimerStarts = true
        XCTAssertNil(rig.model.startTimer(duration: 60, name: "Timer", basisSummary: ""))
        XCTAssertEqual(rig.model.failureNotice?.message, String(localized: "It could not be saved. Try again."))
        XCTAssertTrue(rig.manager.timers.isEmpty)
    }
}

/// A requested change takes effect only once it is saved (TIMER-SAVE).
extension ShootingSessionTests {
    @MainActor
    private func assertRelaunchKeepsTimers(_ rig: SessionRig, _ disk: SessionDisk, _ message: String = "") {
        let restored = SessionRig(disk: disk, now: rig.clock.now)
        XCTAssertEqual(restored.manager.timers, rig.manager.timers, message)
        XCTAssertEqual(restored.model.timers.map(\.order), rig.model.timers.map(\.order), message)
    }

    @MainActor
    func testFailedChangesLeaveEverythingAsItWas() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        let completed = try rig.start(at: 0)
        let running = try rig.start(at: 10, duration: 600)
        let paused = try rig.start(at: 10, duration: 300)
        rig.clock.now = rig.epoch + 20
        rig.model.pauseTimer(id: paused)
        rig.clock.now = rig.epoch + 30
        let before = rig.manager.timers
        let items = rig.model.timers
        let stored = disk.data
        rig.notifications.scheduled = []
        rig.notifications.canceled = []
        var published = 0
        let observation = rig.manager.timersPublisher.dropFirst().sink { _ in published += 1 }
        defer { observation.cancel() }

        let pause = { rig.model.pauseTimer(id: running) }
        let changes: [(name: String, change: () -> Void)] = [
            ("pause", pause),
            ("resume", { rig.model.resumeTimer(id: paused) }),
            ("cancel", { rig.model.cancelTimer(id: running) }),
            ("remove", { rig.model.removeTimer(id: running) }),
            ("clear", { rig.model.clearCompletedTimers() }),
            ("unconfirmed pause", pause),
        ]
        let results: [TimerSnapshotSaveResult] = [.failed, .outOfSpace, .failed, .outOfSpace, .failed, .uncertain]
        for ((name, change), result) in zip(changes, results) {
            if result == .uncertain {
                disk.uncertainNextWrite = true
                disk.blockVerificationOnUncertainWrite = true
            } else {
                disk.failWrites = result
            }
            change()
            disk.failWrites = nil
            XCTAssertEqual(rig.manager.timers, before, name)
            XCTAssertEqual(rig.model.timers, items, name)
            XCTAssertEqual(published, 0, name)
            XCTAssertEqual(rig.notifications.scheduled + rig.notifications.canceled, [], name)
            XCTAssertEqual(rig.model.failureNotice?.title, String(localized: "Timer not changed"), name)
            XCTAssertEqual(rig.model.failureNotice?.message, result == .outOfSpace
                ? String(localized: "There is not enough storage space. Free up space and try again.")
                : String(localized: "It could not be saved. Try again."), name)
            rig.model.dismissFailureNotice()
            if result == .uncertain {
                XCTAssertNotEqual(disk.data, stored, "The unconfirmed change reached the file.")
                disk.readFails = false
                rig.manager.tick()
            }
            XCTAssertEqual(disk.data, stored, name)
            assertRelaunchKeepsTimers(rig, disk, name)
        }

        pause()
        XCTAssertEqual(rig.timer(running)?.status, .paused)
        assertRelaunchKeepsTimers(rig, disk)
        rig.model.resumeTimer(id: paused)
        XCTAssertEqual(rig.timer(paused)?.endDate, rig.epoch + 320)
        XCTAssertEqual(rig.notifications.scheduled, [paused])
        assertRelaunchKeepsTimers(rig, disk)
        rig.model.cancelTimer(id: running)
        XCTAssertEqual(rig.timer(running)?.status, .canceled)
        assertRelaunchKeepsTimers(rig, disk)
        rig.model.clearCompletedTimers()
        XCTAssertNil(rig.timer(completed))
        assertRelaunchKeepsTimers(rig, disk)
        rig.model.removeTimer(id: running)
        XCTAssertEqual(rig.manager.timers.map(\.id), [paused])
        XCTAssertNil(rig.model.failureNotice)
        assertRelaunchKeepsTimers(rig, disk)
    }

    /// The write of a start reaches the file but cannot be confirmed. It counts
    /// as not saved, and the next save leaves no trace of it (TIMER-SAVE-002).
    @MainActor
    func testUnconfirmedStartCountsAsNotSaved() throws {
        for (next, sessionsEnabled) in [("start", true), ("remove", true), ("start", false)] {
            let disk = SessionDisk()
            let rig = SessionRig(disk: disk, sessionsEnabled: sessionsEnabled)
            rig.clock.step = 0.001
            let a = try rig.start(at: 0, duration: 600)
            let paused = try rig.start(at: 5, duration: 300)
            rig.clock.now = rig.epoch + 10
            rig.model.pauseTimer(id: paused)
            let before = rig.manager.timers
            let session = rig.session(a)
            rig.notifications.scheduled = []
            rig.notifications.canceled = []

            let failed = UUID()
            disk.uncertainTimerStart = true
            disk.blockVerificationOnUncertainWrite = true
            rig.clock.now = rig.epoch + 20
            XCTAssertNil(rig.model.startTimer(id: failed, duration: 60, name: "Failed", basisSummary: ""))
            XCTAssertEqual(rig.model.failureNotice, .start(.uncertain))
            rig.model.removeTimer(id: a)
            XCTAssertEqual(rig.model.failureNotice, .change(.uncertain))
            XCTAssertEqual(rig.manager.timers, before, next)
            XCTAssertEqual(rig.notifications.scheduled + rig.notifications.canceled, [], next)
            XCTAssertNil(rig.session(failed))

            // Ending the app here shows what the file kept (TIMER-SAVE-004).
            let kept = SessionDisk()
            kept.data = disk.data
            let interrupted = SessionRig(disk: kept, now: rig.clock.now, sessionsEnabled: sessionsEnabled)
            XCTAssertEqual(interrupted.manager.timers.map(\.id), [a, paused, failed])
            XCTAssertEqual(interrupted.model.timers.first { $0.id == failed }?.name, "Failed")

            disk.readFails = false
            let expected: [UUID]
            if next == "start" {
                rig.clock.now = rig.epoch + 40
                let id = UUID()
                XCTAssertEqual(rig.model.startTimer(id: id, duration: 30, name: "Next", basisSummary: ""), id)
                let started = try XCTUnwrap(rig.timer(id))
                XCTAssertEqual(started.duration, 30)
                XCTAssertEqual(started.startDate.timeIntervalSince(rig.epoch), 40, accuracy: 0.1)
                XCTAssertEqual(rig.timer(paused)?.cancellationReason, .newTimerStarted)
                XCTAssertEqual(rig.notifications.scheduled, [id])
                XCTAssertEqual(rig.session(id), session)
                expected = [a, paused, id]
            } else {
                rig.model.removeTimer(id: a)
                XCTAssertEqual(rig.timer(paused)?.status, .paused)
                expected = [paused]
            }
            XCTAssertEqual(rig.manager.timers.map(\.id), expected, next)

            let restored = SessionRig(disk: disk, now: rig.clock.now, sessionsEnabled: sessionsEnabled)
            XCTAssertEqual(restored.manager.timers, rig.manager.timers, next)
            XCTAssertEqual(restored.model.timers.map(\.name), rig.model.timers.map(\.name), next)
            XCTAssertEqual(Set(restored.model.timers.map(\.order)).count, expected.count, next)
            XCTAssertEqual(expected.map(restored.session), expected.map(rig.session), next)
            XCTAssertNil(restored.session(failed), next)
        }
    }

    @MainActor
    func testTimeDecidedChangesDoNotDependOnSaving() throws {
        let disk = SessionDisk()
        let rig = SessionRig(disk: disk)
        let a = try rig.start(at: 0, duration: 100)
        let paused = try rig.start(at: 5, duration: 600)
        rig.clock.now = rig.epoch + 10
        rig.model.pauseTimer(id: paused)
        disk.failWrites = .failed

        rig.clock.now = rig.epoch + 200
        rig.model.resumeTimer(id: paused)
        XCTAssertEqual(rig.timer(paused)?.cancellationReason, .pauseExpired)
        XCTAssertEqual(rig.timer(paused)?.endDate, rig.epoch + 130)
        rig.manager.tick()
        XCTAssertEqual(rig.timer(a)?.status, .completed)
        XCTAssertNil(rig.model.failureNotice)

        disk.failWrites = nil
        let restored = SessionRig(disk: disk, now: rig.epoch + 300)
        XCTAssertEqual(restored.timer(a)?.endDate, rig.epoch + 100)
        XCTAssertEqual(restored.timer(a)?.status, .completed)
        XCTAssertEqual(restored.timer(paused)?.endDate, rig.epoch + 130)
        XCTAssertEqual(restored.timer(paused)?.status, .canceled)
    }

    @MainActor
    func testStartExplainsFullStorage() {
        for onlyTimer in [false, true] {
            let disk = SessionDisk()
            let rig = SessionRig(disk: disk)
            if onlyTimer {
                disk.failTimerStarts = true
                disk.timerStartFailure = .outOfSpace
            } else {
                disk.failWrites = .outOfSpace
            }
            XCTAssertNil(rig.model.startTimer(duration: 60, name: "Timer", basisSummary: ""))
            XCTAssertTrue(rig.manager.timers.isEmpty)
            XCTAssertEqual(rig.model.failureNotice?.title, String(localized: "Timer could not start"))
            XCTAssertEqual(
                rig.model.failureNotice?.message,
                String(localized: "There is not enough storage space. Free up space and try again.")
            )
        }
    }
}
