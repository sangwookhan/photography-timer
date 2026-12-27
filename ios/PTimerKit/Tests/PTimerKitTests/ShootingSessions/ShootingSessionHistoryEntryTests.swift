// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerCore
@testable import PTimerKit

/// Sessions that remain in History only because of their note.
@MainActor
final class ShootingSessionHistoryEntryTests: XCTestCase {
    func testSessionWithNoteAppearsInHistoryAfterLastTimerIsRemoved() throws {
        let rig = NoteRig()
        let created = rig.clock.now
        let (a, b) = try rig.twoSessions()
        rig.write("해 질 무렵", in: a)
        let title = rig.model.sessions.title(for: a)
        XCTAssertTrue(rig.model.sessionEntries.isEmpty)

        rig.model.removeTimer(id: a)
        let entry = try XCTUnwrap(rig.model.sessionEntries.first)
        XCTAssertEqual(rig.model.sessionEntries.count, 1)
        XCTAssertEqual(entry.sessionID, a)
        XCTAssertEqual(entry.title, title)
        XCTAssertEqual(entry.noteText, "해 질 무렵")
        XCTAssertEqual(entry.createdAt, created)
        XCTAssertEqual(rig.history, [.session(a)])
        XCTAssertEqual(rig.model.timers.map(\.id), [b])
    }

    func testEditingNoteInTimerlessSessionKeepsEntryTime() throws {
        let rig = NoteRig()
        let (a, b) = try rig.twoSessions()
        let entered = rig.clock.now
        rig.write("A", in: a)
        rig.write("B", in: b)
        rig.removeAllTimers()
        let order = rig.history
        rig.clock.now += 600

        let input = rig.write("A, windy", in: a)
        XCTAssertEqual(input.note?.enteredAt, entered)
        XCTAssertEqual(rig.model.sessionEntries.first { $0.sessionID == a }?.noteText, "A, windy")
        XCTAssertEqual(rig.history, order)
    }

    func testTimerlessSessionKeepsTitleAndOrderAfterReload() throws {
        let rig = NoteRig()
        let (a, b) = try rig.twoSessions()
        rig.write("A", in: a)
        rig.write("B", in: b)
        rig.removeAllTimers()

        let relaunched = NoteRig(disk: rig.disk, now: rig.clock.now + 86400)
        XCTAssertEqual(relaunched.model.sessionEntries, rig.model.sessionEntries)
        XCTAssertEqual(relaunched.history, [.session(b), .session(a)])
        XCTAssertNotEqual(relaunched.model.sessionEntries[0].title, relaunched.model.sessionEntries[1].title)
    }

    func testHistoryMergesSessionCreationTimeWithTimerEndTime() throws {
        let rig = NoteRig()
        let first = try rig.start()
        rig.clock.now += 7200
        let noted = try rig.start()
        rig.clock.now += 7200
        let last = try rig.start()
        rig.write("Middle", in: noted)
        rig.clock.now += 60
        rig.manager.tick()
        rig.model.removeTimer(id: noted)

        XCTAssertEqual(rig.history, [.timer(last), .session(noted), .timer(first)])
    }

    func testHistoryMergeKeepsTimerOrderAndResolvesTies() throws {
        let rig = NoteRig()
        let first = try rig.start()
        rig.clock.now += 1
        let second = try rig.start()
        rig.clock.now += 60
        rig.manager.tick()
        let section = try XCTUnwrap(rig.snapshot.sections.first)
        XCTAssertEqual(section.items.map(\.id), [second, first])
        let tie = try XCTUnwrap(section.items.first?.terminalAt)
        let ids = ["1", "2"].map { UUID(uuidString: "00000000-0000-0000-0000-00000000000\($0)")! }
        let sessions = ids.map { ShootingSessionHistoryEntry(sessionID: $0, title: "", createdAt: tie, noteText: "") }

        let merged = rows(TimerWorkspaceListEntry.make(from: rig.snapshot.sections, sessions: sessions))
        XCTAssertEqual(merged, [.timer(second), .session(ids[0]), .session(ids[1]), .timer(first)])

        // Sessions created at the same time resolve by identity.
        let created = Date(timeIntervalSince1970: 1_800_000_000)
        let store = FixedSessionStore(memberships: ids.reversed().map {
            .init(timerID: $0, sessionID: $0, firstStart: created, startedAt: created)
        })
        let ledger = ShootingSessionLedger(store: store)
        XCTAssertEqual(ledger.sessionsWithoutTimers(retained: []).map(\.sessionID), ids)
    }

    func testHistoryCardAppearsOnlyWithoutTimersAndWithNotedSession() throws {
        let rig = NoteRig()
        XCTAssertFalse(rig.model.showsHistoryCard)
        let (a, b) = try rig.twoSessions()
        rig.write("A", in: a)
        XCTAssertFalse(rig.model.showsHistoryCard)
        rig.model.removeTimer(id: a)
        XCTAssertFalse(rig.model.showsHistoryCard)
        rig.model.removeTimer(id: b)
        XCTAssertTrue(rig.model.showsHistoryCard)
        _ = try rig.start()
        XCTAssertFalse(rig.model.showsHistoryCard)

        let unnoted = NoteRig()
        _ = try unnoted.twoSessions()
        unnoted.removeAllTimers()
        XCTAssertFalse(unnoted.model.showsHistoryCard)
    }

    func testSessionWithRemainingTimerHasNoSeparateRow() throws {
        let rig = NoteRig()
        let first = try rig.start()
        rig.clock.now += 60
        let second = try rig.start()
        let session = try XCTUnwrap(rig.session(first))
        XCTAssertEqual(rig.session(second), session)
        rig.write("Shared", in: session)

        rig.model.removeTimer(id: first)
        XCTAssertTrue(rig.model.sessionEntries.isEmpty)
        rig.model.removeTimer(id: second)
        XCTAssertEqual(rig.history, [.session(session)])
    }

    func testTimerlessSessionWithoutNoteIsHidden() throws {
        let rig = NoteRig()
        let (a, b) = try rig.twoSessions()
        rig.write("B", in: b)
        rig.removeAllTimers()
        XCTAssertEqual(rig.history, [.session(b)])
        XCTAssertFalse(rig.model.sessionEntries.contains { $0.sessionID == a })
        XCTAssertEqual(NoteRig(disk: rig.disk, now: rig.clock.now).history, [.session(b)])
    }

    func testClearingHistoryKeepsNotedSessionReachable() throws {
        let rig = NoteRig()
        let (a, _) = try rig.twoSessions()
        rig.write("Kept", in: a)
        rig.clock.now += 60
        rig.manager.tick()
        XCTAssertTrue(rig.snapshot.offersHistoryClear)

        rig.model.clearCompletedTimers()
        XCTAssertTrue(rig.model.timers.isEmpty)
        XCTAssertEqual(rig.history, [.session(a)])
        XCTAssertFalse(rig.snapshot.offersHistoryClear)
        rig.model.clearCompletedTimers()
        XCTAssertEqual(rig.history, [.session(a)])
        XCTAssertEqual(rig.model.makeNoteModel(for: a).note?.text, "Kept")
    }

    func testTimerlessSessionDoesNotChangeNextTimerAssignment() throws {
        // The same starts with and without the note edit give the same grouping.
        for (gap, joins) in [(TimeInterval(1800), true), (3601, false)] {
            for edits in [false, true] {
                let rig = NoteRig()
                let first = try rig.start()
                rig.write("Before", in: first)
                rig.model.removeTimer(id: first)
                rig.clock.now += gap
                if edits { rig.write("After", in: first) }
                let next = try rig.start()
                XCTAssertEqual(rig.session(next) == first, joins, "gap \(gap), edits \(edits)")
                XCTAssertEqual(rig.model.sessionEntries.isEmpty, joins)
            }
        }
    }

    func testPendingAssignmentKeepsSessionRowUntilConfirmed() throws {
        let rig = NoteRig()
        let first = try rig.start()
        rig.write("Kept", in: first)
        rig.model.removeTimer(id: first)
        rig.clock.now += 1800
        rig.disk.failSessionWrites = true
        let next = try rig.start()
        XCTAssertNil(rig.session(next))
        XCTAssertTrue(rig.model.sessions.hasPendingAssignments)
        XCTAssertEqual(rig.model.sessionEntries.map(\.sessionID), [first])

        rig.disk.failSessionWrites = false
        rig.model.retrySessionAssignments()
        XCTAssertEqual(rig.session(next), first)
        XCTAssertTrue(rig.model.sessionEntries.isEmpty)
    }

    func testUnreadableNoteKeepsSessionRowAndOtherHistory() throws {
        let rig = NoteRig()
        let (a, b) = try rig.twoSessions()
        rig.write("A", in: a)
        rig.write("B", in: b)
        rig.removeAllTimers()
        rig.disk.notes[a] = Data("damaged".utf8)

        let relaunched = NoteRig(disk: rig.disk, now: rig.clock.now)
        XCTAssertEqual(relaunched.history, [.session(b), .session(a)])
        XCTAssertEqual(relaunched.model.sessionEntries.map(\.noteText), ["B", nil])
        let input = relaunched.model.makeNoteModel(for: a)
        XCTAssertEqual(input.failure, .load)
        input.acknowledgeFailure()
        XCTAssertEqual(relaunched.history, [.session(b), .session(a)])

        input.text = "New"
        input.save()
        XCTAssertEqual(relaunched.model.sessionEntries.map(\.noteText), ["B", "New"])
    }

    func testTicksDoNotReadNotesAgain() throws {
        let rig = NoteRig()
        let (a, _) = try rig.twoSessions()
        rig.write("A", in: a)
        rig.model.removeTimer(id: a)
        let reads = rig.disk.noteReads
        for _ in 0..<20 {
            rig.clock.now += 0.05
            rig.manager.tick()
        }
        XCTAssertEqual(rig.disk.noteReads, reads)
    }
}

private enum HistoryRow: Equatable {
    case timer(UUID)
    case session(UUID)
}

/// Rows below the History title.
private func rows(_ entries: [TimerWorkspaceListEntry]) -> [HistoryRow] {
    guard let start = entries.firstIndex(where: {
        if case .header(_, isHistory: true) = $0 { return true }
        return false
    }) else { return [] }
    return entries[start...].compactMap {
        switch $0 {
        case .header: return nil
        case .timer(let item): return .timer(item.id)
        case .session(let entry): return .session(entry.sessionID)
        }
    }
}

private struct FixedSessionStore: ShootingSessionStoring {
    let memberships: [ShootingSessionMembership]
    func loadSessions() -> ShootingSessionLoadResult { .loaded(.init(memberships: memberships)) }
    func saveSessions(_ snapshot: PersistentShootingSessions) -> Bool { true }
}

private extension NoteRig {
    var snapshot: BottomSheetWorkspaceSnapshot {
        .make(
            from: model.timers, formatRemaining: { String($0) }, formatShutter: { String($0) },
            ndNotationMode: .stops, timeContext: { _ in nil }, compactCompletedSupplementaryText: { _ in nil }
        )
    }

    var history: [HistoryRow] {
        rows(TimerWorkspaceListEntry.make(from: snapshot.sections, sessions: model.sessionEntries))
    }

    func removeAllTimers() { model.timers.map(\.id).forEach(model.removeTimer(id:)) }
}
