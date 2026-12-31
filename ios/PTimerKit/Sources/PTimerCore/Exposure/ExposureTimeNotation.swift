// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// The one notation for an exposure time (EXPOSURE-060 … 064, 068): a
/// primary value and, in two ranges, the same time in seconds in
/// parentheses. Every range, rounding and unit rule lives here; surfaces
/// draw the two parts and never read them back.
///
/// Display only: calculation, persistence and timers keep the exact
/// seconds (EXPOSURE-063, 069).
public struct ExposureTimeNotation: Equatable, Hashable, Sendable {
    /// `1/15`, `03:20`, `≈2mo`. Carries the `≈` marker.
    public let primaryText: String
    /// `(0.069s)`, parentheses included. `nil` where the notation has none.
    public let secondsText: String?

    /// `1/15 (0.069s)`
    public var fullText: String {
        [primaryText, secondsText].compactMap { $0 }.joined(separator: " ")
    }

    /// `1/15`
    public var shortText: String { primaryText }

    /// `isApproximate` marks a time as approximate for a reason of its own
    /// (EXPOSURE-068); the day scale adds its `≈` by itself, never twice.
    public init(seconds: Double, isApproximate: Bool = false) {
        guard seconds.isFinite, seconds > 0,
              let parts = seconds < 1 ? Self.subSecondParts(seconds) : Self.parts(seconds) else {
            self.init(primaryText: "-", secondsText: nil)
            return
        }
        let marker = isApproximate || parts.isCoarsened ? "≈" : ""
        self.init(primaryText: marker + parts.primary, secondsText: parts.seconds)
    }

    /// A time the photographer entered, where zero is a real value.
    public static func entered(seconds: Double) -> ExposureTimeNotation {
        seconds == 0
            ? ExposureTimeNotation(primaryText: "0s", secondsText: nil)
            : ExposureTimeNotation(seconds: seconds)
    }

    /// A Base Shutter the photographer picked: its ladder label (`25s`, whose
    /// exact time is 23.8 s), or the short form off the ladder.
    public static func selectedShutterText(seconds: Double) -> String {
        ExposureScale.oneThirdStopShutterCameraLabel(forSeconds: seconds)
            ?? ExposureTimeNotation(seconds: seconds).shortText
    }

    private init(primaryText: String, secondsText: String?) {
        self.primaryText = primaryText
        self.secondsText = secondsText
    }
}

private extension ExposureTimeNotation {
    struct Parts {
        let primary: String
        var seconds: String?
        /// The day scale's own `≈` (EXPOSURE-061).
        var isCoarsened = false
    }

    /// Absorbs binary error just below a tie.
    static let tieTolerance = 1e-9

    /// Rounds to a whole number, ties up.
    static func roundedUp(_ value: Double) -> Double {
        floor(value + 0.5 + tieTolerance)
    }

    /// Whole numbers stay `Double`: a huge finite value would trap in `Int`.
    static func whole(_ value: Double) -> String {
        String(format: "%.0f", value)
    }

    static func twoDigits(_ value: Double) -> String {
        String(format: "%02.0f", value)
    }

    // MARK: Under 1 s

    /// The Base Shutter ladder up to and including 1 s, in stops.
    static let ladder: [(stops: Double, label: String)] = zip(
        ExposureScale.oneThirdStop.shutterSteps,
        ExposureScale.oneThirdStopShutterCameraLabels
    )
    .filter { $0.0.seconds <= 1 }
    .map { (log2($0.0.seconds), $0.1) }

    static func subSecondParts(_ seconds: Double) -> Parts? {
        guard let primary = shutterLabel(seconds) else { return nil }
        guard seconds >= 0.01 else { return Parts(primary: primary) }
        let milliseconds = roundedUp(seconds * 1_000)
        guard milliseconds < 1_000 else { return Parts(primary: primary) }
        return Parts(primary: primary, seconds: String(format: "(0.%03.0fs)", milliseconds))
    }

    /// The nearest ladder label in stops, or `1/N` past the fast end
    /// (EXPOSURE-064). `nil` when `1/seconds` overflows.
    static func shutterLabel(_ seconds: Double) -> String? {
        let stops = log2(seconds)
        if let fastest = ladder.first, fastest.stops - stops > 1.0 / 6 + tieTolerance {
            let reciprocal = 1 / seconds
            return reciprocal.isFinite ? "1/\(whole(roundedUp(reciprocal)))" : nil
        }
        // The ladder runs from short to long, so a tie moves to the longer.
        var nearest: (distance: Double, label: String)?
        for entry in ladder {
            let distance = abs(entry.stops - stops)
            if distance <= (nearest?.distance ?? .infinity) + tieTolerance {
                nearest = (distance, entry.label)
            }
        }
        return nearest?.label
    }

    // MARK: From 1 s

    /// Takes the range from the rounded value, so `60s` and `01:60` never
    /// appear.
    static func parts(_ seconds: Double) -> Parts {
        let tenths = roundedUp(seconds * 10)
        if tenths < 600 {
            let fraction = tenths.truncatingRemainder(dividingBy: 10)
            let wholeSeconds = whole((tenths - fraction) / 10)
            return Parts(primary: fraction == 0 ? "\(wholeSeconds)s" : "\(wholeSeconds).\(whole(fraction))s")
        }

        let total = roundedUp(seconds)
        guard total < 86_400 else {
            // Stops where the time left stops, so an enormous time stays short.
            return dayParts(days: floor(min(total, Double(Int.max)) / 86_400))
        }
        let hours = floor(total / 3_600)
        let minutes = floor(total.truncatingRemainder(dividingBy: 3_600) / 60)
        let clock = [minutes, total.truncatingRemainder(dividingBy: 60)]
        return Parts(
            primary: (hours > 0 ? [hours] + clock : clock).map(twoDigits).joined(separator: ":"),
            seconds: "(\(whole(total))s)"
        )
    }

    /// One coarse bucket on fixed 30-day months and 365-day years
    /// (EXPOSURE-061).
    static func dayParts(days: Double) -> Parts {
        if days < 30 {
            return Parts(primary: "\(whole(days))d")
        }
        if days < 365 {
            let remainder = days.truncatingRemainder(dividingBy: 30)
            let months = "\(whole(floor(days / 30)))mo"
            return Parts(
                primary: remainder == 0 ? months : "\(months) \(whole(remainder))d",
                isCoarsened: true
            )
        }
        return Parts(primary: "\(whole(floor(days / 365)))y", isCoarsened: true)
    }
}
