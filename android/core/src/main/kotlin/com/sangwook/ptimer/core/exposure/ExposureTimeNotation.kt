// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.core.exposure

import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.log2

/**
 * The one notation for an exposure time (EXPOSURE-060 … 064, 068): a primary
 * value and, in two ranges, the same time in seconds in parentheses. Every
 * range, rounding and unit rule lives here; surfaces draw the two parts and
 * never read them back.
 *
 * Display only: calculation, persistence and timers keep the exact seconds
 * (EXPOSURE-063, 069). Port of iOS `ExposureTimeNotation` (PTimerCore).
 */
@ConsistentCopyVisibility
data class ExposureTimeNotation private constructor(
    /** `1/15`, `03:20`, `≈2mo`. Carries the `≈` marker. */
    val primaryText: String,
    /** `(0.069s)`, parentheses included. Null where the notation has none. */
    val secondsText: String?,
) {
    /** `1/15 (0.069s)` */
    val fullText: String get() = listOfNotNull(primaryText, secondsText).joinToString(" ")

    /** `1/15` */
    val shortText: String get() = primaryText

    private class Parts(
        val primary: String,
        val seconds: String? = null,
        /** The day scale's own `≈` (EXPOSURE-061). */
        val isCoarsened: Boolean = false,
    )

    companion object {
        /**
         * [isApproximate] marks a time as approximate for a reason of its own
         * (EXPOSURE-068); the day scale adds its `≈` by itself, never twice.
         */
        fun of(seconds: Double, isApproximate: Boolean = false): ExposureTimeNotation {
            val parts = when {
                !seconds.isFinite() || seconds <= 0 -> null
                seconds < 1 -> subSecondParts(seconds)
                else -> parts(seconds)
            } ?: return ExposureTimeNotation("-", null)
            val marker = if (isApproximate || parts.isCoarsened) "≈" else ""
            return ExposureTimeNotation(marker + parts.primary, parts.seconds)
        }

        /** A time the photographer entered or a range bound, where zero is a real value. */
        fun entered(seconds: Double): ExposureTimeNotation =
            if (seconds == 0.0) ExposureTimeNotation("0s", null) else of(seconds)

        /**
         * A Base Shutter the photographer picked: its ladder label (`25s`,
         * whose exact time is 23.8 s), or the short form off the ladder.
         */
        fun selectedShutterText(seconds: Double): String =
            ExposureScale.oneThirdStopShutterCameraLabel(seconds) ?: of(seconds).shortText

        /** Absorbs binary error just below a tie. */
        private const val TIE_TOLERANCE = 1e-9

        /** Rounds to a whole number, ties up. */
        private fun roundedUp(value: Double): Double = floor(value + 0.5 + TIE_TOLERANCE)

        /** `Locale.ROOT` keeps the digits the same in every device language. */
        private fun whole(value: Double): String = String.format(Locale.ROOT, "%.0f", value)

        private fun twoDigits(value: Double): String = String.format(Locale.ROOT, "%02.0f", value)

        // Under 1 s

        /** The Base Shutter ladder up to and including 1 s, in stops. */
        private val ladder: List<Pair<Double, String>> =
            ExposureScale.oneThirdStop.shutterSteps
                .zip(ExposureScale.oneThirdStopShutterCameraLabels)
                .filter { (step, _) -> step.seconds <= 1 }
                .map { (step, label) -> log2(step.seconds) to label }

        private fun subSecondParts(seconds: Double): Parts? {
            val primary = shutterLabel(seconds) ?: return null
            if (seconds < 0.01) return Parts(primary)
            val milliseconds = roundedUp(seconds * 1_000)
            if (milliseconds >= 1_000) return Parts(primary)
            return Parts(primary, String.format(Locale.ROOT, "(0.%03.0fs)", milliseconds))
        }

        /**
         * The nearest ladder label in stops, or `1/N` past the fast end
         * (EXPOSURE-064). Null when `1/seconds` overflows.
         */
        private fun shutterLabel(seconds: Double): String? {
            val stops = log2(seconds)
            if (ladder.first().first - stops > 1.0 / 6 + TIE_TOLERANCE) {
                val reciprocal = 1 / seconds
                return if (reciprocal.isFinite()) "1/${whole(roundedUp(reciprocal))}" else null
            }
            // The ladder runs from short to long, so a tie moves to the longer.
            var nearestDistance = Double.POSITIVE_INFINITY
            var nearestLabel: String? = null
            for ((entryStops, label) in ladder) {
                val distance = abs(entryStops - stops)
                if (distance <= nearestDistance + TIE_TOLERANCE) {
                    nearestDistance = distance
                    nearestLabel = label
                }
            }
            return nearestLabel
        }

        // From 1 s

        /** Takes the range from the rounded value, so `60s` and `01:60` never appear. */
        private fun parts(seconds: Double): Parts {
            val tenths = roundedUp(seconds * 10)
            if (tenths < 600) {
                val fraction = tenths % 10
                val wholeSeconds = whole((tenths - fraction) / 10)
                return Parts(if (fraction == 0.0) "${wholeSeconds}s" else "$wholeSeconds.${whole(fraction)}s")
            }

            val total = roundedUp(seconds)
            if (total >= 86_400) return dayParts(floor(total / 86_400))
            val hours = floor(total / 3_600)
            val clock = listOf(floor(total % 3_600 / 60), total % 60)
            return Parts(
                primary = (if (hours > 0) listOf(hours) + clock else clock).joinToString(":", transform = ::twoDigits),
                seconds = "(${whole(total)}s)",
            )
        }

        /** One coarse bucket on fixed 30-day months and 365-day years (EXPOSURE-061). */
        private fun dayParts(days: Double): Parts {
            if (days < 30) return Parts("${whole(days)}d")
            if (days >= 365) return Parts("${whole(floor(days / 365))}y", isCoarsened = true)
            val remainder = days % 30
            val months = "${whole(floor(days / 30))}mo"
            return Parts(if (remainder == 0.0) months else "$months ${whole(remainder)}d", isCoarsened = true)
        }
    }
}
