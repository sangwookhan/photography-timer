// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation
import PTimerCore

@MainActor
public final class ShootingSessionLedger {
    public private(set) var confirmed: [UUID: ShootingSessionMembership] = [:]
    public private(set) var hasPendingAssignments = false
    private let store: ShootingSessionStoring
    private var snapshot = PersistentShootingSessions()
    private var loaded = false

    public init(store: ShootingSessionStoring) {
        self.store = store
        reloadIfNeeded()
    }

    private func reloadIfNeeded() {
        guard !loaded else { return }
        guard case .loaded(let stored) = store.loadSessions() else { return }
        snapshot = stored
        confirmed = Dictionary(stored.memberships.map { ($0.timerID, $0) }, uniquingKeysWith: { first, _ in first })
        loaded = true
    }

    /// All retained starts participate, including ones whose assignment save failed.
    /// The original policy is captured with each activity so a retry cannot apply a
    /// later debug mode retroactively.
    public func reconcile(activities: [(id: UUID, order: Int, activity: ShootingSessionActivity)]) {
        reloadIfNeeded()
        guard loaded else {
            hasPendingAssignments = !activities.isEmpty
            return
        }
        let ordered = activities.sorted {
            if $0.order != $1.order { return $0.order < $1.order }
            if $0.activity.startedAt != $1.activity.startedAt {
                return $0.activity.startedAt < $1.activity.startedAt
            }
            return $0.id.uuidString < $1.id.uuidString
        }
        var assigned = Set(snapshot.memberships.map(\.timerID))
        for item in ordered where !assigned.contains(item.id) {
            let start = item.activity.startedAt
            let latest = snapshot.latest
            let connects = latest.map {
                item.activity.policy.connects(start: start, firstStart: $0.firstStart, latestStart: $0.startedAt)
            } ?? false
            // The first Timer's stable identity also seeds its session identity.
            // A retry after an interrupted write therefore cannot create a new ID.
            let membership = ShootingSessionMembership(
                timerID: item.id,
                sessionID: connects ? (latest?.sessionID ?? item.id) : item.id,
                firstStart: connects ? (latest?.firstStart ?? start) : start,
                startedAt: start
            )
            snapshot.memberships.append(membership)
            snapshot.latest = membership
            assigned.insert(item.id)
        }
        savePending()
    }

    /// Returns whether every membership is durable.
    @discardableResult
    private func savePending() -> Bool {
        guard snapshot.memberships.contains(where: { confirmed[$0.timerID] == nil }) else {
            hasPendingAssignments = false
            return true
        }
        guard store.saveSessions(snapshot) else {
            hasPendingAssignments = true
            return false
        }
        confirmed = Dictionary(snapshot.memberships.map { ($0.timerID, $0) }, uniquingKeysWith: { first, _ in first })
        hasPendingAssignments = false
        return true
    }

    /// The session an activity at `date` would belong to. A new session gets an
    /// identity here but is not stored until `recordNoteActivity`.
    func noteDestination(at date: Date, policy: ShootingSessionPolicy) -> ShootingSessionNoteDestination {
        reloadIfNeeded()
        guard loaded else { return .unavailable }
        guard let latest = snapshot.latest,
              policy.connects(start: date, firstStart: latest.firstStart, latestStart: latest.startedAt) else {
            return .new(UUID())
        }
        return .existing(latest.sessionID)
    }

    private func isDurable(_ sessionID: UUID) -> Bool {
        confirmed.values.contains { $0.sessionID == sessionID }
    }

    /// Makes an assigned but still pending session durable before its note is
    /// written, so a note reported as unsaved cannot appear later.
    func prepareForNote(in sessionID: UUID) -> Bool {
        guard loaded else { return false }
        let isPending = !isDurable(sessionID) && snapshot.memberships.contains { $0.sessionID == sessionID }
        return !isPending || savePending()
    }

    /// Counts a saved note as activity. Returns false only when the session
    /// itself could not be stored; an activity that failed to save in a durable
    /// session stays pending like a Timer assignment.
    func recordNoteActivity(in sessionID: UUID, at date: Date) -> Bool {
        guard loaded else { return false }
        let previous = snapshot
        let wasDurable = isDurable(sessionID)
        // The latest activity can outlive its own unreadable membership record.
        let firstStart = (previous.memberships + [previous.latest].compactMap { $0 })
            .first { $0.sessionID == sessionID }?.firstStart
        // Like a first Timer, the first note shares its identity with the
        // session, so a retry cannot create a second one.
        let isIdentityUsed = previous.memberships.contains { $0.timerID == sessionID }
        let activity = ShootingSessionMembership(
            timerID: isIdentityUsed ? UUID() : sessionID,
            sessionID: sessionID,
            firstStart: firstStart ?? date,
            startedAt: date
        )
        snapshot.memberships.append(activity)
        snapshot.latest = activity
        if savePending() || wasDurable { return true }
        snapshot = previous
        hasPendingAssignments = previous.memberships.contains { confirmed[$0.timerID] == nil }
        return false
    }

    public func title(for sessionID: UUID) -> String {
        var seen = Set<UUID>()
        for member in snapshot.memberships where seen.insert(member.sessionID).inserted {
            if member.sessionID == sessionID {
                return String(localized: "Session \(seen.count)")
            }
        }
        return String(localized: "Session")
    }

    public func sections(for sessionID: UUID, from snapshot: BottomSheetWorkspaceSnapshot) -> [TimerWorkspaceSection] {
        snapshot.sections.compactMap { section in
            let items = section.items.filter { confirmed[$0.id]?.sessionID == sessionID }
            return items.isEmpty ? nil : TimerWorkspaceSection(title: section.title, items: items)
        }
    }

    /// Sessions with no surviving confirmed Timer, newest first. A
    /// Timer whose assignment is still pending does not count as a member.
    func sessionsWithoutTimers(retained timerIDs: Set<UUID>) -> [(sessionID: UUID, createdAt: Date)] {
        let occupied = Set(confirmed.values.filter { timerIDs.contains($0.timerID) }.map(\.sessionID))
        let created = Dictionary(
            confirmed.values.filter { !occupied.contains($0.sessionID) }.map { ($0.sessionID, $0.firstStart) },
            uniquingKeysWith: min
        )
        return created
            .map { (sessionID: $0.key, createdAt: $0.value) }
            .sorted {
                $0.createdAt != $1.createdAt
                    ? $0.createdAt > $1.createdAt
                    : $0.sessionID.uuidString < $1.sessionID.uuidString
            }
    }

    public func membership(for timerID: UUID) -> ShootingSessionMembership? { confirmed[timerID] }
}
