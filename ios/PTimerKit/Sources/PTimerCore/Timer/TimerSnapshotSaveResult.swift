// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation

public enum TimerSnapshotSaveResult: Equatable {
    case saved
    case failed
    /// Confirmed not saved because storage is full.
    case outOfSpace
    /// Not confirmed as saved, so treated as not saved (TIMER-SAVE-002).
    case uncertain
}
