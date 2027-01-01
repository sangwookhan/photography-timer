// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerCore
@testable import PTimerKit

@MainActor
final class ShootingSessionNoteTests: XCTestCase {
    func testNoteStaysInItsSessionAfterReload() throws {
        let rig = NoteRig()
        let (a, b) = try rig.twoSessions()
        rig.write("해 질 무렵", in: a)

        let relaunched = NoteRig(disk: rig.disk, now: rig.clock.now + 60)
        let restored = relaunched.model.makeNoteModel(for: a)
        XCTAssertEqual(restored.note?.text, "해 질 무렵")
        XCTAssertEqual(restored.text, "해 질 무렵")
        XCTAssertEqual(restored.note?.enteredAt, rig.clock.now)
        XCTAssertNil(relaunched.model.makeNoteModel(for: b).note)
    }

    func testEditingNoteKeepsOneNoteAndEntryTimeAfterReload() throws {
        let rig = NoteRig()
        let (a, _) = try rig.twoSessions()
        let entered = rig.clock.now
        rig.write("Wind", in: a)
        rig.clock.now += 600
        rig.write("Strong wind", in: a)

        XCTAssertEqual(rig.disk.notes.count, 1)
        let restored = NoteRig(disk: rig.disk, now: rig.clock.now).model.makeNoteModel(for: a)
        XCTAssertEqual(restored.note?.text, "Strong wind")
        XCTAssertEqual(restored.note?.enteredAt, entered)
    }

    func testAddingNoteToPastSessionKeepsCurrentSession() throws {
        let rig = NoteRig()
        let (past, current) = try rig.twoSessions()
        let archive = rig.disk.archive
        let timers = rig.model.timers
        rig.clock.now += 1800
        rig.write("Added later", in: past)

        XCTAssertEqual(rig.disk.archive, archive)
        XCTAssertEqual(rig.model.timers, timers)
        // Within an hour of the current session's Timer, not of the note's session.
        let next = try rig.start()
        XCTAssertEqual(rig.session(next), current)
    }

    func testFailedSaveKeepsInputAndExistingNotes() throws {
        let rig = NoteRig()
        let (a, b) = try rig.twoSessions()
        rig.write("Saved", in: a)
        rig.write("Other", in: b)
        let stored = rig.disk.notes

        rig.disk.failNoteWrites = true
        let input = rig.write("Not saved", in: a)
        XCTAssertEqual(input.failure, .save)
        XCTAssertEqual(input.text, "Not saved")
        XCTAssertEqual(input.note?.text, "Saved")
        input.acknowledgeFailure()
        XCTAssertNil(input.failure)
        XCTAssertEqual(input.text, "Not saved")
        XCTAssertEqual(rig.disk.notes, stored)
    }

    func testRetryAfterFailedSaveStoresLatestText() throws {
        let rig = NoteRig()
        let (a, _) = try rig.twoSessions()
        let requested = rig.clock.now
        rig.disk.failNoteWrites = true
        let input = rig.write("Wind", in: a)
        XCTAssertNil(input.note)
        input.acknowledgeFailure()

        rig.disk.failNoteWrites = false
        rig.clock.now += 300
        input.text = "Wind, cloudy"
        input.save()
        XCTAssertNil(input.failure)
        XCTAssertEqual(rig.disk.notes.count, 1)
        let restored = rig.model.makeNoteModel(for: a)
        XCTAssertEqual(restored.note?.text, "Wind, cloudy")
        XCTAssertEqual(restored.note?.enteredAt, requested)
    }

    func testUnreadableNoteFileIsReportedThenTreatedAsMissing() throws {
        let rig = NoteRig()
        let (a, _) = try rig.twoSessions()
        rig.write("Lost", in: a)
        let valid = try XCTUnwrap(rig.disk.notes[a])
        var future = try XCTUnwrap(JSONSerialization.jsonObject(with: valid) as? [String: Any])
        future["schemaVersion"] = 2

        for damaged in [Data("damaged".utf8), try JSONSerialization.data(withJSONObject: future), nil] {
            rig.disk.notes[a] = damaged ?? valid
            rig.disk.failNoteReads = damaged == nil
            let input = rig.model.makeNoteModel(for: a)
            XCTAssertEqual(input.failure, .load)
            input.acknowledgeFailure()
            XCTAssertNil(input.failure)
            XCTAssertNil(input.note)
            XCTAssertEqual(input.text, "")

            input.text = "New"
            input.save()
            rig.disk.failNoteReads = false
            XCTAssertEqual(rig.model.makeNoteModel(for: a).note?.text, "New")
        }
    }

    func testUnreadableNoteFileDoesNotAffectOtherSessions() throws {
        let rig = NoteRig()
        let (a, b) = try rig.twoSessions()
        rig.write("A", in: a)
        rig.write("B", in: b)
        let archive = rig.disk.archive
        rig.disk.notes[a] = Data("damaged".utf8)

        let relaunched = NoteRig(disk: rig.disk, now: rig.clock.now)
        XCTAssertEqual(relaunched.model.makeNoteModel(for: a).failure, .load)
        XCTAssertEqual(relaunched.model.makeNoteModel(for: b).note?.text, "B")
        XCTAssertNil(relaunched.model.makeNoteModel(for: b).failure)
        XCTAssertEqual(relaunched.model.timers.map(\.id), rig.model.timers.map(\.id))
        XCTAssertEqual(relaunched.model.sessions.confirmed, rig.model.sessions.confirmed)
        XCTAssertEqual(rig.disk.archive, archive)
    }

    func testDeletingAllSessionTimersKeepsNotes() throws {
        let rig = NoteRig()
        let (a, b) = try rig.twoSessions()
        rig.write("Kept", in: a)
        let title = rig.model.sessions.title(for: a)
        rig.clock.now += 60
        rig.manager.tick()
        rig.model.removeTimer(id: a)
        XCTAssertEqual(rig.model.makeNoteModel(for: a).note?.text, "Kept")
        rig.model.clearCompletedTimers()
        XCTAssertTrue(rig.model.timers.isEmpty)

        let relaunched = NoteRig(disk: rig.disk, now: rig.clock.now)
        XCTAssertEqual(relaunched.model.makeNoteModel(for: a).note?.text, "Kept")
        XCTAssertEqual(relaunched.model.sessions.title(for: a), title)
        XCTAssertNotEqual(a, b)
    }

    func testMissingNoteFileLoadsWithoutChangingExistingRecords() throws {
        let rig = NoteRig()
        let (a, _) = try rig.twoSessions()
        let archive = rig.disk.archive

        let relaunched = NoteRig(disk: rig.disk, now: rig.clock.now)
        let input = relaunched.model.makeNoteModel(for: a)
        XCTAssertNil(input.note)
        XCTAssertNil(input.failure)
        XCTAssertEqual(relaunched.model.timers.map(\.id), rig.model.timers.map(\.id))
        XCTAssertEqual(rig.disk.archive, archive)
        XCTAssertTrue(rig.disk.notes.isEmpty)
    }

    func testBlankNoteCannotBeSaved() throws {
        let rig = NoteRig()
        let (a, _) = try rig.twoSessions()
        for blank in ["", "   ", "\n\t "] {
            XCTAssertFalse(rig.write(blank, in: a).canSave)
        }
        XCTAssertTrue(rig.disk.notes.isEmpty)
        rig.write(" Kept as entered ", in: a)
        rig.write("  ", in: a)
        XCTAssertEqual(rig.model.makeNoteModel(for: a).note?.text, " Kept as entered ")
    }

    func testAppCompositionUsesProvidedNoteStore() {
        let disk = NoteDisk()
        func make(sessionsEnabled: Bool) -> ViewModelDependencies {
            ViewModelDependencies(
                calculator: ExposureCalculator(),
                timerManager: RuntimeBackedTimerManaging(dateProvider: { Date(timeIntervalSince1970: 1_800_000_000) }),
                presetFilms: [],
                contextPersistenceStore: NoOpCalculatorContextStore(),
                cameraSlotSessionPersistenceStore: NoOpCameraSlotSessionPersistenceStore(),
                metadataPersistenceStore: NoOpTimerMetadataPersistenceStore(),
                lockScreenTargetExposer: NoOpLockScreenTimerTargetExposer(),
                customFilmLibrary: CustomFilmLibrary(store: NoOpCustomFilmLibraryStore()),
                shootingSessionNoteStore: ShootingSessionNoteRepository(read: disk.readNote, write: disk.writeNote),
                shootingSessionsEnabled: sessionsEnabled
            )
        }
        let off = ExposureCalculatorViewModel(dependencies: make(sessionsEnabled: false))
        XCTAssertFalse(off.shootingSessionWorkspace.isShootingSessionEnabled, "Every composition passes the flag on.")
        let dependencies = make(sessionsEnabled: true)
        let coordinator = WorkspaceCoordinator(dependencies: dependencies)
        let viewModel = ExposureCalculatorViewModel(dependencies: dependencies)
        for workspace in [coordinator.viewModel.shootingSessionWorkspace, viewModel.shootingSessionWorkspace] {
            let sessionID = UUID()
            let input = workspace.makeNoteModel(for: sessionID)
            input.text = "Stored"
            input.save()
            XCTAssertNotNil(disk.notes[sessionID])
        }
    }
}

final class NoteClock {
    var now: Date
    init(_ now: Date) { self.now = now }
}

final class NoteDisk {
    var archive: Data?
    var notes: [UUID: Data] = [:]
    var failSessionWrites = false
    var noteReads = 0
    var failNoteReads = false
    var failNoteWrites = false

    /// Fails only writes that change session memberships.
    func writeArchive(_ data: Data) -> TimerSnapshotSaveResult {
        if failSessionWrites, sessions(in: data) != archive.flatMap(sessions(in:)) { return .failed }
        archive = data
        return .saved
    }

    private func sessions(in data: Data) -> NSObject? {
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["sessions"] as? NSObject
    }

    func readNote(_ sessionID: UUID) throws -> Data? {
        noteReads += 1
        if failNoteReads { throw CocoaError(.fileReadUnknown) }
        return notes[sessionID]
    }

    func writeNote(_ sessionID: UUID, _ data: Data) throws {
        if failNoteWrites { throw CocoaError(.fileWriteOutOfSpace) }
        notes[sessionID] = data
    }
}

@MainActor
final class NoteRig {
    let disk: NoteDisk
    let clock: NoteClock
    let manager: RuntimeBackedTimerManaging
    let model: TimerWorkspaceModel

    init(disk: NoteDisk = NoteDisk(), now: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
        let clock = NoteClock(now)
        let records = TimerRecordRepository(read: { disk.archive }, write: disk.writeArchive)
        self.disk = disk
        self.clock = clock
        manager = RuntimeBackedTimerManaging(
            dateProvider: { clock.now }, persistenceStore: TimerRecordRuntimeStore(repository: records)
        )
        model = TimerWorkspaceModel(
            timerManager: manager, metadataPersistenceStore: TimerRecordMetadataStore(repository: records),
            defaultName: { _ in "Timer" }, sessionStore: records,
            noteStore: ShootingSessionNoteRepository(read: disk.readNote, write: disk.writeNote)
        )
    }

    func start() throws -> UUID {
        manager.tick()
        return try XCTUnwrap(model.startTimer(duration: 2, name: "Timer", basisSummary: ""))
    }

    /// Two sessions separated by more than the one-hour connection window.
    func twoSessions() throws -> (past: UUID, current: UUID) {
        let first = try start()
        clock.now += 7200
        let second = try start()
        return (try XCTUnwrap(session(first)), try XCTUnwrap(session(second)))
    }

    func session(_ timer: UUID) -> UUID? { model.sessions.membership(for: timer)?.sessionID }

    @discardableResult
    func write(_ text: String, in sessionID: UUID) -> ShootingSessionNoteModel {
        let input = model.makeNoteModel(for: sessionID)
        input.text = text
        input.save()
        return input
    }
}
