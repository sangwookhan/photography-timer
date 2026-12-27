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

    func testUnwritableDirectoryReportsFailure() throws {
        let blocked = makeDirectory()
        try Data().write(to: blocked)
        let store = ViewModelDependencyFactory.makeSessionNotes(directory: blocked)
        XCTAssertThrowsError(try store.saveNote(.init(sessionID: UUID(), text: "A", enteredAt: .now)))
    }
}
