// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// One session's note as stored in that session's own file.
public struct PersistentShootingSessionNote: Codable, Equatable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    public let sessionID: UUID
    public let text: String
    public let enteredAt: Date

    public init(sessionID: UUID, text: String, enteredAt: Date) {
        self.schemaVersion = Self.currentSchemaVersion
        self.sessionID = sessionID
        self.text = text
        self.enteredAt = enteredAt
    }
}

public protocol ShootingSessionNoteStoring {
    /// Returns nil when the session has no note; throws when a stored note is unreadable.
    func loadNote(for sessionID: UUID) throws -> PersistentShootingSessionNote?
    func saveNote(_ note: PersistentShootingSessionNote) throws
}

public struct NoOpShootingSessionNoteStore: ShootingSessionNoteStoring {
    public init() {}
    public func loadNote(for sessionID: UUID) throws -> PersistentShootingSessionNote? { nil }
    public func saveNote(_ note: PersistentShootingSessionNote) throws {}
}

/// Encodes notes one file per session. File access is supplied by the app.
public struct ShootingSessionNoteRepository: ShootingSessionNoteStoring {
    private let read: (UUID) throws -> Data?
    private let write: (UUID, Data) throws -> Void

    /// `read` returns nil only when the file does not exist. `write` must leave
    /// the previous file unchanged when it throws.
    public init(read: @escaping (UUID) throws -> Data?, write: @escaping (UUID, Data) throws -> Void) {
        self.read = read
        self.write = write
    }

    public func loadNote(for sessionID: UUID) throws -> PersistentShootingSessionNote? {
        guard let data = try read(sessionID) else { return nil }
        let note = try JSONDecoder().decode(PersistentShootingSessionNote.self, from: data)
        guard note.schemaVersion == PersistentShootingSessionNote.currentSchemaVersion,
              note.sessionID == sessionID else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return note
    }

    public func saveNote(_ note: PersistentShootingSessionNote) throws {
        try write(note.sessionID, JSONEncoder().encode(note))
    }
}
