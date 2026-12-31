// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Time left is outside the exposure time notation (EXPOSURE-066): it never
/// shows a fraction, parentheses or `≈`.
extension ExposureTimeNotation {
    /// Full-screen card: exact to the millisecond, larger zero units
    /// omitted, e.g. `1y 23d 00:00:00`.
    public static func timeLeftText(seconds: Double) -> String {
        // Within `Int`, like the compact text, so the units below stay exact.
        let safeSeconds = min(normalizedTimeLeft(seconds), Double(Int.max))

        if safeSeconds < 60 {
            return "\(trimmedMilliseconds(safeSeconds))s"
        }

        let secondsPerMinute = 60
        let secondsPerHour = 60 * secondsPerMinute
        let secondsPerDay = 24 * secondsPerHour
        let secondsPerMonth = 30 * secondsPerDay
        let secondsPerYear = 365 * secondsPerDay

        let years = Int(saturating: safeSeconds / Double(secondsPerYear))
        var remainder = safeSeconds - (Double(years) * Double(secondsPerYear))
        let months = Int(saturating: remainder / Double(secondsPerMonth))
        remainder -= Double(months) * Double(secondsPerMonth)
        let days = Int(saturating: remainder / Double(secondsPerDay))
        remainder -= Double(days) * Double(secondsPerDay)
        let hours = Int(saturating: remainder / Double(secondsPerHour))
        remainder -= Double(hours) * Double(secondsPerHour)
        let minutes = Int(saturating: remainder / Double(secondsPerMinute))
        remainder -= Double(minutes) * Double(secondsPerMinute)
        let secondText = clockSeconds(remainder)

        guard safeSeconds >= Double(secondsPerHour) else {
            return String(format: "%02ld:%@", minutes, secondText)
        }

        let clock = String(format: "%02ld:%02ld:%@", hours, minutes, secondText)
        return [(years, "y"), (months, "mo"), (days, "d")]
            .filter { $0.0 > 0 }
            .map { "\($0.0)\($0.1)" }
            .joined(separator: " ")
            .appending(safeSeconds >= Double(secondsPerDay) ? " \(clock)" : clock)
    }

    /// Compact card and canceled record: one decimal under 10 s, then whole
    /// seconds, a clock from 1 minute up to 1 day, then at most two units.
    /// Months read `mo`, never the `m` of minutes.
    public static func compactTimeLeftText(seconds: Double) -> String {
        let clamped = normalizedTimeLeft(seconds)

        if clamped < 10 {
            return String(format: "%.1fs", (clamped * 10).rounded() / 10)
        }

        let roundedDown = Int(saturating: clamped)

        if roundedDown < 60 {
            return "\(roundedDown)s"
        }

        if roundedDown < 3_600 {
            return String(format: "%02d:%02d", roundedDown / 60, roundedDown % 60)
        }

        if roundedDown < 86_400 {
            return String(
                format: "%02d:%02d:%02d",
                roundedDown / 3_600,
                roundedDown % 3_600 / 60,
                roundedDown % 60
            )
        }

        let units: [(label: String, seconds: Int)] = [
            ("y", 31_536_000),
            ("mo", 2_592_000),
            ("d", 86_400),
            ("h", 3_600),
            ("m", 60),
        ]

        var remaining = roundedDown
        var parts: [String] = []
        for unit in units where remaining >= unit.seconds && parts.count < 2 {
            parts.append("\(remaining / unit.seconds)\(unit.label)")
            remaining %= unit.seconds
        }
        return parts.joined(separator: " ")
    }

    /// The window for resuming a paused timer, e.g. `1:59`.
    public static func resumeCountdownText(seconds: Double) -> String {
        let whole = Int(ceil(seconds))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    private static func normalizedTimeLeft(_ seconds: Double) -> Double {
        guard seconds.isFinite else {
            return 0
        }

        let clamped = max(0, seconds)
        return clamped < ExposureCalculator.stabilityEpsilon ? 0 : clamped
    }

    private static func trimmedMilliseconds(_ seconds: Double) -> String {
        let raw = String(format: "%.3f", (seconds * 1_000).rounded() / 1_000)
        return raw.replacingOccurrences(
            of: #"(\.\d*?[1-9])0+$|\.0+$"#,
            with: "$1",
            options: .regularExpression
        )
    }

    private static func clockSeconds(_ seconds: Double) -> String {
        if abs(seconds.rounded() - seconds) < 0.0001 {
            return String(format: "%02ld", Int(saturating: seconds.rounded()))
        }

        let wholeSeconds = Int(saturating: seconds)
        let milliseconds = Int(saturating: ((seconds - Double(wholeSeconds)) * 1_000).rounded())

        if milliseconds == 1_000 {
            return String(format: "%02d", wholeSeconds + 1)
        }

        return String(format: "%02d.%03d", wholeSeconds, milliseconds)
    }
}
