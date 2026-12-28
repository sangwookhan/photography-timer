// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Pure value type shared by the app's Live Activity, the widget extension,
/// and the lock-screen coordinator. Lives in PTimerCore so the widget can use
/// it without depending on the full PTimerKit layer.
public struct ScheduledTimerTarget: Codable, Equatable, Hashable {
    public let timerID: UUID
    public let timerName: String
    /// Exact exposure time, drawn apart from the name so the name truncates
    /// first (EXPOSURE-067). `nil` when `timerName` is a saved name that
    /// already holds its time, and in a target an earlier version sent.
    public let exposureSeconds: Double?
    public let endDate: Date

    public init(timerID: UUID, timerName: String, exposureSeconds: Double? = nil, endDate: Date) {
        self.timerID = timerID
        self.timerName = timerName
        self.exposureSeconds = exposureSeconds
        self.endDate = endDate
    }
}
