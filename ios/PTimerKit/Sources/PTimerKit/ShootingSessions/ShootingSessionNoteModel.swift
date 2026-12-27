// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Combine
import Foundation

/// Where a note opened from the shooting screen belongs, fixed when it opens.
enum ShootingSessionNoteDestination: Equatable {
    case existing(UUID)
    case new(UUID)
    /// Session data could not be read, so the session is unknown.
    case unavailable
}

/// Owns the note input of one open session destination.
@MainActor
public final class ShootingSessionNoteModel: ObservableObject, Identifiable {
    public enum Failure {
        case load
        case save
        case sessionUnavailable
    }

    public enum SessionState {
        case existing
        case new
        case unavailable
    }

    /// Present only for a note opened from the shooting screen, whose saves
    /// count as session activity.
    struct ActivityRecording {
        let prepare: () -> Bool
        let record: (Date) -> Bool
    }

    @Published public private(set) var note: PersistentShootingSessionNote?
    @Published public var text = ""
    @Published public private(set) var failure: Failure?

    @Published public private(set) var sessionState: SessionState
    public let sessionID: UUID
    private let store: ShootingSessionNoteStoring
    private let now: () -> Date
    private let onSaved: () -> Void
    private let activity: ActivityRecording?
    /// Kept across retries so a failed save does not move the entry time or
    /// the activity time.
    private var saveRequest: Date?

    public convenience init(
        sessionID: UUID,
        store: ShootingSessionNoteStoring,
        now: @escaping () -> Date,
        onSaved: @escaping () -> Void = {}
    ) {
        self.init(
            sessionID: sessionID, sessionState: .existing, store: store, now: now, activity: nil, onSaved: onSaved
        )
    }

    init(
        sessionID: UUID,
        sessionState: SessionState,
        store: ShootingSessionNoteStoring,
        now: @escaping () -> Date,
        activity: ActivityRecording?,
        onSaved: @escaping () -> Void
    ) {
        self.sessionState = sessionState
        self.activity = activity
        self.sessionID = sessionID
        self.store = store
        self.now = now
        self.onSaved = onSaved
        guard sessionState == .existing else { return }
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
        guard sessionState != .unavailable else {
            failure = .sessionUnavailable
            return
        }
        let requestedAt = saveRequest ?? now()
        saveRequest = requestedAt
        let candidate = PersistentShootingSessionNote(
            sessionID: sessionID, text: text, enteredAt: note?.enteredAt ?? requestedAt
        )
        guard activity?.prepare() ?? true,
              (try? store.saveNote(candidate)) != nil,
              activity?.record(requestedAt) ?? true else {
            failure = .save
            return
        }
        saveRequest = nil
        note = candidate
        sessionState = .existing
        onSaved()
    }

    public func acknowledgeFailure() { failure = nil }
}
