// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Combine
import Foundation

/// Owns the note input of one open session destination.
@MainActor
public final class ShootingSessionNoteModel: ObservableObject {
    public enum Failure {
        case load
        case save
    }

    @Published public private(set) var note: PersistentShootingSessionNote?
    @Published public var text = ""
    @Published public private(set) var failure: Failure?

    private let sessionID: UUID
    private let store: ShootingSessionNoteStoring
    private let now: () -> Date
    private let onSaved: () -> Void
    /// Kept across retries so a failed first save does not move the entry time.
    private var firstSaveRequest: Date?

    public init(
        sessionID: UUID,
        store: ShootingSessionNoteStoring,
        now: @escaping () -> Date,
        onSaved: @escaping () -> Void = {}
    ) {
        self.sessionID = sessionID
        self.store = store
        self.now = now
        self.onSaved = onSaved
        do {
            note = try store.loadNote(for: sessionID)
            text = note?.text ?? ""
        } catch {
            failure = .load
        }
    }

    public var canSave: Bool {
        text != note?.text && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func save() {
        guard canSave else { return }
        let enteredAt = note?.enteredAt ?? firstSaveRequest ?? now()
        firstSaveRequest = enteredAt
        let candidate = PersistentShootingSessionNote(sessionID: sessionID, text: text, enteredAt: enteredAt)
        do {
            try store.saveNote(candidate)
            note = candidate
            onSaved()
        } catch {
            failure = .save
        }
    }

    public func acknowledgeFailure() { failure = nil }
}
