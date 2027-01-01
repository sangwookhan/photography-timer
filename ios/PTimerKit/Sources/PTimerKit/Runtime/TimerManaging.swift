// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Combine
import Foundation
import PTimerCore

/// Minimal app-facing boundary onto the timer coordinator. PTimerKit models
/// (e.g. `TimerWorkspaceModel`) depend on this protocol instead of the app's
/// concrete `TimerManager`, so they stay free of the RunLoop / UIKit OS layer.
/// The app's `TimerManager` conforms to it.
@MainActor
public protocol TimerManaging: AnyObject {
    var timers: [TimerState] { get }
    var timersPublisher: AnyPublisher<[TimerState], Never> { get }
    var currentDate: Date { get }
    var startSaveResult: TimerSnapshotSaveResult { get }

    @discardableResult
    func start(id: UUID, duration: TimeInterval) -> UUID?
    /// The changes below take effect only when they return `.saved`.
    @discardableResult
    func pause(id: UUID) -> TimerSnapshotSaveResult
    @discardableResult
    func resume(id: UUID) -> TimerSnapshotSaveResult
    @discardableResult
    func cancel(id: UUID) -> TimerSnapshotSaveResult
    @discardableResult
    func remove(id: UUID) -> TimerSnapshotSaveResult
    @discardableResult
    func removeCompletedTimers() -> TimerSnapshotSaveResult
    func reconcile(now: Date?)
    func acknowledgeCancellationNotices(ids: Set<UUID>)
}

public extension TimerManaging {
    var startSaveResult: TimerSnapshotSaveResult { .saved }
}
