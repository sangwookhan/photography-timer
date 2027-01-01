// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import XCTest
import PTimerKit
@testable import PTimer

/// Covers the production file adapter behind `ShootingSessionNoteStoring`.
@MainActor
final class ShootingSessionNoteFileTests: XCTestCase {
    private func makeDirectory() -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: "session-notes-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }

    func testEachSessionNoteUsesItsOwnFile() throws {
        let directory = makeDirectory()
        let store = ViewModelDependencyFactory.makeSessionNotes(directory: directory)
        let a = PersistentShootingSessionNote(sessionID: UUID(), text: "A", enteredAt: Date(timeIntervalSince1970: 1))
        let b = PersistentShootingSessionNote(sessionID: UUID(), text: "B", enteredAt: Date(timeIntervalSince1970: 2))
        XCTAssertNil(try store.loadNote(for: a.sessionID))
        try store.saveNote(a)
        try store.saveNote(b)

        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).count, 2)
        try Data("damaged".utf8).write(to: directory.appending(path: "\(a.sessionID.uuidString).json"))
        let reopened = ViewModelDependencyFactory.makeSessionNotes(directory: directory)
        XCTAssertThrowsError(try reopened.loadNote(for: a.sessionID))
        XCTAssertEqual(try reopened.loadNote(for: b.sessionID), b)
    }

    func testAppCompositionReopensTimerlessSessionFromFiles() throws {
        let directory = makeDirectory()
        func launch() -> TimerWorkspaceModel {
            let dependencies = ViewModelDependencyFactory.production(recordsDirectory: directory)
            return WorkspaceCoordinator(dependencies: dependencies).viewModel.shootingSessionWorkspace
        }

        let first = launch()
        XCTAssertTrue(first.timers.isEmpty)
        let timerID = try XCTUnwrap(first.startTimer(duration: 600, name: "Timer", basisSummary: ""))
        let sessionID = try XCTUnwrap(first.sessions.membership(for: timerID)?.sessionID)
        let input = first.makeNoteModel(for: sessionID)
        input.text = "Wind"
        input.save()
        first.removeTimer(id: timerID)
        XCTAssertEqual(first.sessionEntries.map(\.sessionID), [sessionID])
        XCTAssertTrue(first.showsHistoryCard)

        let second = launch()
        XCTAssertTrue(second.timers.isEmpty)
        XCTAssertEqual(second.sessionEntries, first.sessionEntries)
        XCTAssertTrue(second.showsHistoryCard)
        let reopened = second.makeNoteModel(for: sessionID)
        XCTAssertEqual(reopened.note?.enteredAt, input.note?.enteredAt)
        reopened.text = "Strong wind"
        reopened.save()

        XCTAssertEqual(launch().sessionEntries.map(\.noteText), ["Strong wind"])
    }

    func testAppCompositionJoinsTimerToNoteCreatedSessionFromFiles() throws {
        let directory = makeDirectory()
        func launch() -> TimerWorkspaceModel {
            let dependencies = ViewModelDependencyFactory.production(recordsDirectory: directory)
            return WorkspaceCoordinator(dependencies: dependencies).viewModel.shootingSessionWorkspace
        }

        let first = launch()
        let input = first.makeShootingNoteModel()
        XCTAssertEqual(input.sessionState, .new)
        input.text = "Fog"
        input.save()
        XCTAssertNil(input.failure)
        XCTAssertTrue(first.showsHistoryCard)

        let second = launch()
        XCTAssertEqual(second.sessionEntries, first.sessionEntries)
        XCTAssertEqual(second.sessionEntries.map(\.sessionID), [input.sessionID])
        let timerID = try XCTUnwrap(second.startTimer(duration: 600, name: "Timer", basisSummary: ""))
        XCTAssertEqual(second.sessions.membership(for: timerID)?.sessionID, input.sessionID)
        XCTAssertTrue(second.sessionEntries.isEmpty)

        let third = launch()
        XCTAssertEqual(third.sessions.membership(for: timerID)?.sessionID, input.sessionID)
        let reopened = third.makeShootingNoteModel()
        XCTAssertEqual(reopened.sessionID, input.sessionID)
        XCTAssertEqual(reopened.text, "Fog")
    }

    /// Sessions and notes made while on stay byte for byte through an off
    /// launch that removes every timer, and show again when on (SESSION-AVAIL-006, -007).
    func testSessionDataSurvivesOnOffOn() throws {
        let directory = makeDirectory()
        func launch(sessions: Bool) -> TimerWorkspaceModel {
            let dependencies = ViewModelDependencyFactory.production(
                recordsDirectory: directory, shootingSessionsEnabled: sessions
            )
            return WorkspaceCoordinator(dependencies: dependencies).viewModel.shootingSessionWorkspace
        }
        func storedSessions() throws -> String {
            let data = try Data(contentsOf: directory.appending(path: "timer-records.json"))
            let archive = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            return try XCTUnwrap(archive["sessions"] as? String)
        }

        let sessionID: UUID
        do {
            let on = launch(sessions: true)
            let long = try XCTUnwrap(on.startTimer(duration: 600, name: "Long", basisSummary: ""))
            let short = try XCTUnwrap(on.startTimer(duration: 0.05, name: "Short", basisSummary: ""))
            sessionID = try XCTUnwrap(on.sessions.membership(for: long)?.sessionID)
            XCTAssertEqual(on.sessions.membership(for: short)?.sessionID, sessionID)
            let input = on.makeNoteModel(for: sessionID)
            input.text = "Wind"
            input.save()
            XCTAssertNil(input.failure)
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            on.reconcileTimersAfterAppBecomesActive()
            XCTAssertEqual(on.timers.first { $0.id == short }?.status, .completed)
        }
        let noteURL = directory.appending(path: "session-notes/\(sessionID.uuidString).json")
        let note = try Data(contentsOf: noteURL)
        let sessions = try storedSessions()

        do {
            let off = launch(sessions: false)
            XCTAssertEqual(off.timers.count, 2)
            let long = try XCTUnwrap(off.timers.first { $0.status != .completed }?.id)
            off.removeTimer(id: long)
            off.clearCompletedTimers()
            XCTAssertTrue(off.timers.isEmpty)
            XCTAssertFalse(off.showsHistoryCard)
            XCTAssertTrue(off.sessionEntries.isEmpty)
            XCTAssertEqual(try storedSessions(), sessions)
            XCTAssertEqual(try Data(contentsOf: noteURL), note)
            if let export = ProcessInfo.processInfo.environment["PTIMER_R1_FIXTURE_DIR"] {
                try? FileManager.default.removeItem(atPath: export)
                try FileManager.default.copyItem(atPath: directory.path, toPath: export)
            }
            XCTAssertNotNil(off.startTimer(duration: 600, name: "Off", basisSummary: ""))
        }

        let on = launch(sessions: true)
        let started = try XCTUnwrap(on.timers.first?.id)
        XCTAssertEqual(on.timers.count, 1)
        XCTAssertEqual(on.sessionEntries.map(\.sessionID), [sessionID])
        XCTAssertEqual(on.sessionEntries.map(\.noteText), ["Wind"])
        XCTAssertNil(on.sessions.membership(for: started))
        XCTAssertFalse(on.sessions.hasPendingAssignments)
        XCTAssertEqual(try storedSessions(), sessions)
        XCTAssertEqual(try Data(contentsOf: noteURL), note)
    }

    /// Changes that real files refuse are not applied, and the reason the
    /// system gives reaches the notice (TIMER-SAVE-002).
    func testFailedChangeThroughRealFiles() throws {
        let directory = makeDirectory()
        addTeardownBlock {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        }
        var isFull = false
        func launch() -> TimerWorkspaceModel {
            let dependencies = ViewModelDependencyFactory.production(
                recordsDirectory: directory, shootingSessionsEnabled: false,
                writeRecords: { data, url in
                    if isFull { throw CocoaError(.fileWriteOutOfSpace) }
                    try data.write(to: url, options: .atomic)
                }
            )
            return WorkspaceCoordinator(dependencies: dependencies).viewModel.shootingSessionWorkspace
        }

        let first = launch()
        let id = try XCTUnwrap(first.startTimer(duration: 600, name: "Timer", basisSummary: ""))
        let endDate = try XCTUnwrap(first.timers.first?.endDate)
        func assertUnchanged(_ model: TimerWorkspaceModel, line: UInt = #line) {
            XCTAssertEqual(model.timers.map(\.id), [id], line: line)
            XCTAssertEqual(model.timers.first?.status, .running, line: line)
            XCTAssertEqual(
                model.timers.first?.endDate?.timeIntervalSince(endDate) ?? .infinity, 0, accuracy: 0.001, line: line
            )
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        for change in [first.pauseTimer, first.removeTimer] {
            change(id)
            assertUnchanged(first)
            XCTAssertEqual(first.failureNotice?.message, String(localized: "It could not be saved. Try again."))
            first.dismissFailureNotice()
        }
        assertUnchanged(launch())
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)

        isFull = true
        first.removeTimer(id: id)
        assertUnchanged(first)
        XCTAssertEqual(
            first.failureNotice?.message,
            String(localized: "There is not enough storage space. Free up space and try again.")
        )
        first.dismissFailureNotice()
        isFull = false
        assertUnchanged(launch())

        first.removeTimer(id: id)
        XCTAssertNil(first.failureNotice)
        XCTAssertTrue(launch().timers.isEmpty)
    }

    /// One rule for both apps: debug builds on, release builds off (SESSION-AVAIL-001).
    func testShootingSessionAvailabilityMatchesSharedExamples() throws {
        struct Case: Decodable {
            let buildType: String
            let enabled: Bool
        }
        struct Flag: Decodable {
            let flag: String
            let cases: [Case]
        }
        struct Examples: Decodable {
            let flags: [Flag]
        }
        var repositoryRoot = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { repositoryRoot.deleteLastPathComponent() }
        let data = try Data(contentsOf: repositoryRoot.appending(path: "shared/test-fixtures/feature-flags.json"))
        let examples = try JSONDecoder().decode(Examples.self, from: data)
        let flag = try XCTUnwrap(examples.flags.first { $0.flag == "shootingRecord" })
        XCTAssertEqual(flag.cases.map(\.buildType), ["debug", "release"])
        #if DEBUG
        let buildType = "debug"
        #else
        let buildType = "release"
        #endif
        let example = try XCTUnwrap(flag.cases.first { $0.buildType == buildType })
        XCTAssertEqual(FeatureFlags.shootingRecord, example.enabled)
    }

    func testUnwritableDirectoryReportsFailure() throws {
        let blocked = makeDirectory()
        try Data().write(to: blocked)
        let store = ViewModelDependencyFactory.makeSessionNotes(directory: blocked)
        XCTAssertThrowsError(try store.saveNote(.init(sessionID: UUID(), text: "A", enteredAt: .now)))
    }
}
