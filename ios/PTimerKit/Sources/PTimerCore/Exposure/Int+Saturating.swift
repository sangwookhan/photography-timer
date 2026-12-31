// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

extension Int {
    /// The whole part of `value`, stopping at the largest or smallest `Int`
    /// where `Int(value)` would stop the app; not a number is 0. For display
    /// text of a time without an upper limit. Matches Kotlin's `toLong()`.
    public init(saturating value: Double) {
        if value.isNaN {
            self = 0
        } else {
            self = Int(exactly: value.rounded(.towardZero)) ?? (value < 0 ? .min : .max)
        }
    }
}
