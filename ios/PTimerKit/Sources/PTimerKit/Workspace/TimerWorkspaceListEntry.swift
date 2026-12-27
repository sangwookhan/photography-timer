// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// One identity space lets SwiftUI move an existing timer between sections
/// instead of destroying its Active row and inserting a different History row.
public enum TimerWorkspaceListEntry: Identifiable, Equatable {
    case header(title: String, isHistory: Bool)
    case timer(BottomSheetLargeItem)
    case session(ShootingSessionHistoryEntry)

    public var id: String {
        switch self {
        case .header(let title, _): return "section:\(title)"
        case .timer(let item): return "timer:\(item.id.uuidString)"
        case .session(let entry): return "session:\(entry.sessionID.uuidString)"
        }
    }

    /// `sessions` must be ordered newest first. They take their place in
    /// History by creation time without changing the order of its timers.
    public static func make(
        from sections: [TimerWorkspaceSection],
        sessions: [ShootingSessionHistoryEntry] = []
    ) -> [Self] {
        var entries = sections.flatMap { section -> [Self] in
            [.header(title: section.title, isHistory: section.isCompletedSection)]
                + (section.isCompletedSection
                    ? merge(section.items, with: sessions)
                    : section.items.map(Self.timer))
        }
        if !sessions.isEmpty, !sections.contains(where: \.isCompletedSection) {
            entries.append(.header(title: TimerWorkspaceSection.historyTitle, isHistory: true))
            entries += sessions.map(Self.session)
        }
        return entries
    }

    private static func merge(
        _ timers: [BottomSheetLargeItem],
        with sessions: [ShootingSessionHistoryEntry]
    ) -> [Self] {
        var remaining = sessions[...]
        var merged: [Self] = []
        for timer in timers {
            // At equal times the timer comes first.
            while let next = remaining.first, next.createdAt > (timer.terminalAt ?? .distantPast) {
                merged.append(.session(next))
                remaining.removeFirst()
            }
            merged.append(.timer(timer))
        }
        return merged + remaining.map(Self.session)
    }
}
