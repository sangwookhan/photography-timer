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

    func testUnwritableDirectoryReportsFailure() throws {
        let blocked = makeDirectory()
        try Data().write(to: blocked)
        let store = ViewModelDependencyFactory.makeSessionNotes(directory: blocked)
        XCTAssertThrowsError(try store.saveNote(.init(sessionID: UUID(), text: "A", enteredAt: .now)))
    }
}
