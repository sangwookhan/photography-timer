// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// A session that stays in History only because of its note: every Timer
/// that belonged to it has been removed.
public struct ShootingSessionHistoryEntry: Identifiable, Equatable {
    public let sessionID: UUID
    public let title: String
    /// Start of the session's first Timer, even after that Timer is removed.
    public let createdAt: Date
    /// Nil when the note file exists but cannot be read.
    public let noteText: String?

    public var id: UUID { sessionID }
}
