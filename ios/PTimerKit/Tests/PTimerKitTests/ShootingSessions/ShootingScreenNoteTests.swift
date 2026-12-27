// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerCore
@testable import PTimerKit

/// Notes opened from the shooting screen, without choosing a session.
@MainActor
final class ShootingScreenNoteTests: XCTestCase {
    func testNoteWithoutSessionCreatesSessionThatSurvivesReload() throws {
        let rig = NoteRig()
        let saved = rig.clock.now
        let input = rig.model.makeShootingNoteModel()
        XCTAssertEqual(input.sessionState, .new)
        XCTAssertEqual(input.text, "")
        input.text = "안개"
        input.save()

        XCTAssertNil(input.failure)
        XCTAssertEqual(input.sessionState, .existing)
        let entry = try XCTUnwrap(rig.model.sessionEntries.first)
        XCTAssertEqual(rig.model.sessionEntries.count, 1)
        XCTAssertEqual(entry.sessionID, input.sessionID)
        XCTAssertEqual(entry.noteText, "안개")
        XCTAssertEqual(entry.createdAt, saved)
        XCTAssertTrue(rig.model.showsHistoryCard)

        let relaunched = NoteRig(disk: rig.disk, now: saved + 86400)
        XCTAssertEqual(relaunched.model.sessionEntries, [entry])
        XCTAssertEqual(relaunched.model.makeNoteModel(for: entry.sessionID).note?.enteredAt, saved)
    }

    func testTimerWithinWindowJoinsNoteCreatedSession() throws {
        let rig = NoteRig()
        let input = rig.writeWhileShooting("Before")
        rig.clock.now += 3600
        let timer = try rig.start()
        XCTAssertEqual(rig.session(timer), input.sessionID)
        XCTAssertTrue(rig.model.sessionEntries.isEmpty)
        XCTAssertEqual(rig.model.makeNoteModel(for: input.sessionID).note?.text, "Before")
    }

    func testHomeNoteOpensContinuingSessionNote() throws {
        let rig = NoteRig()
        let (_, current) = try rig.twoSessions()
        let empty = rig.model.makeShootingNoteModel()
        XCTAssertEqual(empty.sessionID, current)
        XCTAssertEqual(empty.sessionState, .existing)
        XCTAssertEqual(empty.text, "")
        empty.text = "First"
        empty.save()

        let reopened = rig.model.makeShootingNoteModel()
        XCTAssertEqual(reopened.sessionID, current)
        XCTAssertEqual(reopened.text, "First")
        let entered = reopened.note?.enteredAt
        rig.clock.now += 60
        reopened.text += ", second"
        reopened.save()
        let stored = rig.model.makeNoteModel(for: current).note
        XCTAssertEqual(stored?.text, "First, second")
        XCTAssertEqual(stored?.enteredAt, entered)
        XCTAssertEqual(rig.disk.notes.count, 1)

        // A session whose Timers were all removed still continues.
        rig.model.timers.map(\.id).forEach(rig.model.removeTimer(id:))
        XCTAssertEqual(rig.model.makeShootingNoteModel().sessionID, current)
    }

    func testHomeNoteExtendsConnectionWindow() throws {
        let rig = NoteRig()
        let first = try rig.start()
        rig.clock.now += 50 * 60
        rig.writeWhileShooting("Midway")
        rig.clock.now += 40 * 60

        // The activity also counts after relaunch.
        let relaunched = NoteRig(disk: rig.disk, now: rig.clock.now)
        let next = try relaunched.start()
        XCTAssertEqual(relaunched.session(next), rig.session(first))

        // Every successful save counts, but text that did not change cannot be saved.
        let open = relaunched.model.makeShootingNoteModel()
        open.text = "One"
        open.save()
        let archive = relaunched.disk.archive
        relaunched.clock.now += 50 * 60
        XCTAssertFalse(open.canSave)
        open.save()
        XCTAssertEqual(relaunched.disk.archive, archive)
        open.text = "Two"
        open.save()
        relaunched.clock.now += 50 * 60
        XCTAssertEqual(relaunched.session(try relaunched.start()), rig.session(first))
    }

    func testTimerAfterWindowStartsNewSessionAfterNote() throws {
        let rig = NoteRig()
        let input = rig.writeWhileShooting("Evening")
        rig.clock.now += 3601
        let timer = try rig.start()
        XCTAssertNotEqual(rig.session(timer), input.sessionID)
        XCTAssertEqual(rig.model.sessionEntries.map(\.sessionID), [input.sessionID])
    }

    func testHomeNoteAtAdmissionLimitCreatesNewSession() throws {
        let rig = NoteRig()
        let first = rig.writeWhileShooting("0")
        let start = rig.clock.now
        for step in 1...9 {
            rig.clock.now = start + Double(step) * 3200 - 1
            XCTAssertEqual(rig.writeWhileShooting("\(step)").sessionID, first.sessionID)
        }
        XCTAssertEqual(rig.clock.now, start + 28_799)
        rig.clock.now = start + 28_800
        let input = rig.model.makeShootingNoteModel()
        XCTAssertEqual(input.sessionState, .new)
        XCTAssertNotEqual(input.sessionID, first.sessionID)
    }

    func testUnsavedHomeNoteCreatesNoSessionOrActivity() throws {
        let rig = NoteRig()
        let input = rig.model.makeShootingNoteModel()
        input.text = "Draft"
        input.text = "  "
        input.save()
        XCTAssertNil(rig.disk.archive)
        XCTAssertTrue(rig.disk.notes.isEmpty)
        XCTAssertTrue(rig.model.sessionEntries.isEmpty)

        let first = try rig.start()
        rig.clock.now += 3000
        rig.model.makeShootingNoteModel().text = "Draft"
        rig.clock.now += 1000
        XCTAssertNotEqual(rig.session(try rig.start()), rig.session(first))
    }

    func testNoteFromHistoryIsNotActivity() throws {
        let rig = NoteRig()
        let input = rig.writeWhileShooting("Home")
        let archive = rig.disk.archive
        rig.clock.now += 3000
        rig.write("From History", in: input.sessionID)
        XCTAssertEqual(rig.disk.archive, archive)
        rig.clock.now += 1000
        XCTAssertNotEqual(rig.session(try rig.start()), input.sessionID)
    }

    func testHomeNoteLeavesPausedTimerUnchanged() throws {
        let rig = NoteRig()
        rig.manager.tick()
        let id = try XCTUnwrap(rig.model.startTimer(duration: 7200, name: "Long", basisSummary: ""))
        rig.clock.now += 3650
        rig.model.pauseTimer(id: id)
        rig.clock.now += 10
        rig.manager.tick()
        let timers = rig.model.timers
        let session = rig.session(id)

        let input = rig.writeWhileShooting("New place")
        XCTAssertNotEqual(input.sessionID, session)
        XCTAssertEqual(rig.model.timers, timers)
        XCTAssertEqual(rig.model.timers.first?.status, .paused)
        XCTAssertEqual(rig.session(id), session)
    }

    func testHomeNoteKeepsSessionChosenWhenOpened() throws {
        let rig = NoteRig()
        let first = try rig.start()
        rig.clock.now += 3000
        let input = rig.model.makeShootingNoteModel()
        rig.clock.now += 3000
        input.text = "Slow writer"
        input.save()
        XCTAssertEqual(input.sessionID, rig.session(first))
        XCTAssertNotNil(rig.disk.notes[input.sessionID])
        rig.clock.now += 3000
        XCTAssertEqual(rig.session(try rig.start()), rig.session(first))
    }

    func testClockChangeWhileInputIsOpenKeepsChosenSession() throws {
        let rig = NoteRig()
        let first = try rig.start()
        rig.clock.now += 3000
        let input = rig.model.makeShootingNoteModel()
        rig.clock.now -= 5000
        input.text = "Clock moved"
        input.save()
        XCTAssertNil(input.failure)
        XCTAssertEqual(input.sessionID, rig.session(first))
        XCTAssertNotNil(rig.disk.notes[input.sessionID])

        // An input opened before the previous activity belongs to a new session.
        let other = NoteRig()
        _ = try other.start()
        other.clock.now -= 60
        XCTAssertEqual(other.model.makeShootingNoteModel().sessionState, .new)
    }

    func testFailedNewSessionSaveLeavesNoSessionAndRetryCreatesOne() throws {
        for failsNote in [true, false] {
            let rig = NoteRig()
            let requested = rig.clock.now
            rig.disk.failNoteWrites = failsNote
            rig.disk.failSessionWrites = !failsNote
            let input = rig.writeWhileShooting("Kept")
            XCTAssertEqual(input.failure, .save)
            XCTAssertEqual(input.text, "Kept")
            XCTAssertNil(input.note)
            XCTAssertEqual(input.sessionState, .new)
            XCTAssertTrue(rig.model.sessionEntries.isEmpty)
            XCTAssertFalse(rig.model.sessions.hasPendingAssignments)
            XCTAssertTrue(NoteRig(disk: rig.disk, now: rig.clock.now).model.sessionEntries.isEmpty)

            rig.disk.failNoteWrites = false
            rig.disk.failSessionWrites = false
            rig.clock.now += 300
            input.acknowledgeFailure()
            input.save()
            XCTAssertNil(input.failure)
            let relaunched = NoteRig(disk: rig.disk, now: rig.clock.now)
            XCTAssertEqual(relaunched.model.sessionEntries.map(\.noteText), ["Kept"])
            XCTAssertEqual(relaunched.model.sessionEntries.first?.createdAt, requested)
            XCTAssertEqual(relaunched.model.sessions.confirmed.count, 1)
        }
    }

    func testFailedHomeNoteSaveKeepsPreviousNoteAndActivity() throws {
        let rig = NoteRig()
        let first = try rig.start()
        let session = try XCTUnwrap(rig.session(first))
        rig.write("Saved", in: session)
        rig.clock.now += 3000
        let archive = rig.disk.archive
        rig.disk.failNoteWrites = true
        let input = rig.writeWhileShooting("Not saved")
        XCTAssertEqual(input.failure, .save)
        XCTAssertEqual(rig.disk.archive, archive)
        XCTAssertEqual(rig.model.makeNoteModel(for: session).note?.text, "Saved")
        rig.clock.now += 1000
        XCTAssertNotEqual(rig.session(try rig.start()), session)
    }

    func testFailedActivitySaveKeepsNoteAndIsRecordedLater() throws {
        let rig = NoteRig()
        let first = try rig.start()
        rig.clock.now += 3000
        rig.disk.failSessionWrites = true
        let input = rig.writeWhileShooting("Saved")
        XCTAssertNil(input.failure)
        XCTAssertEqual(rig.model.makeNoteModel(for: input.sessionID).note?.text, "Saved")

        rig.disk.failSessionWrites = false
        rig.model.retrySessionAssignments()
        XCTAssertFalse(rig.model.sessions.hasPendingAssignments)
        let relaunched = NoteRig(disk: rig.disk, now: rig.clock.now + 3000)
        XCTAssertEqual(relaunched.session(try relaunched.start()), rig.session(first))
    }

    func testUnreadableSessionDataIsNotOverwrittenByHomeNote() throws {
        let source = NoteRig()
        source.writeWhileShooting("Saved")
        let valid = try XCTUnwrap(source.disk.archive)
        let notes = source.disk.notes
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: valid) as? [String: Any])
        root["sessions"] = Data("damaged".utf8).base64EncodedString()

        for damaged in [Data("damaged".utf8), try JSONSerialization.data(withJSONObject: root)] {
            source.disk.archive = damaged
            let rig = NoteRig(disk: source.disk, now: source.clock.now)
            let input = rig.writeWhileShooting("Not saved")
            XCTAssertEqual(input.sessionState, .unavailable)
            XCTAssertEqual(input.failure, .sessionUnavailable)
            XCTAssertEqual(input.text, "Not saved")
            input.acknowledgeFailure()
            input.save()
            XCTAssertEqual(input.failure, .sessionUnavailable)
            XCTAssertEqual(rig.disk.archive, damaged)
            XCTAssertEqual(rig.disk.notes, notes)
        }
    }

    func testPendingMembershipIsSavedBeforeHomeNote() throws {
        let rig = NoteRig()
        rig.disk.failSessionWrites = true
        let timer = try rig.start()
        XCTAssertNil(rig.session(timer))
        let input = rig.writeWhileShooting("Wind")
        XCTAssertEqual(input.failure, .save)
        XCTAssertTrue(rig.disk.notes.isEmpty)

        rig.disk.failSessionWrites = false
        rig.model.retrySessionAssignments()
        XCTAssertEqual(rig.session(timer), input.sessionID)
        XCTAssertNil(rig.model.makeNoteModel(for: input.sessionID).note)

        input.acknowledgeFailure()
        input.save()
        XCTAssertNil(input.failure)
        XCTAssertEqual(rig.model.makeNoteModel(for: input.sessionID).note?.text, "Wind")
    }
}

private extension NoteRig {
    /// Saves a note the way the shooting screen's note action does.
    @discardableResult
    func writeWhileShooting(_ text: String) -> ShootingSessionNoteModel {
        let input = model.makeShootingNoteModel()
        input.text = text
        input.save()
        return input
    }
}
