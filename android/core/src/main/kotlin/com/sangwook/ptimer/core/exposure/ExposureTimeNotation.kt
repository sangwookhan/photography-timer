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
            // Stops where the time left stops, so an enormous time stays short.
            if (total >= 86_400) return dayParts(floor(total.coerceAtMost(Long.MAX_VALUE.toDouble()) / 86_400))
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

        // Time left

        /**
         * A running or stopped timer's time left, down to the millisecond
         * (EXPOSURE-066). It is not an exposure time: no fractions, `≈` or
         * parentheses.
         */
        fun timeLeftText(seconds: Double): String {
            // Within `Long`, like the compact text, so the units below stay exact.
            val safeSeconds = nonNegative(seconds).coerceAtMost(Long.MAX_VALUE.toDouble())

            if (safeSeconds < 1) return "${trimmedMilliseconds(safeSeconds)}s"
            if (safeSeconds < 60) return shortSecondsText(safeSeconds)

            val secondsPerMinute = 60L
            val secondsPerHour = 60 * secondsPerMinute
            val secondsPerDay = 24 * secondsPerHour
            val secondsPerMonth = 30 * secondsPerDay
            val secondsPerYear = 365 * secondsPerDay

            val years = (safeSeconds / secondsPerYear).toLong()
            var remainder = safeSeconds - years * secondsPerYear
            val months = (remainder / secondsPerMonth).toLong()
            remainder -= months * secondsPerMonth
            val days = (remainder / secondsPerDay).toLong()
            remainder -= days * secondsPerDay
            val hours = (remainder / secondsPerHour).toLong()
            remainder -= hours * secondsPerHour
            val minutes = (remainder / secondsPerMinute).toLong()
            remainder -= minutes * secondsPerMinute
            val secondText = formattedClockSeconds(remainder)

            if (years > 0) {
                return formatDatePrefix(years, months, days, String.format(Locale.ROOT, "%02d:%02d:%s", hours, minutes, secondText))
            }
            if (months > 0) {
                return formatDatePrefix(0, months, days, String.format(Locale.ROOT, "%02d:%02d:%s", hours, minutes, secondText))
            }
            if (days > 0) {
                return formatDatePrefix(0, 0, days, String.format(Locale.ROOT, "%02d:%02d:%s", hours, minutes, secondText))
            }
            if (safeSeconds >= secondsPerHour) {
                val totalHours = (safeSeconds / secondsPerHour).toLong()
                return String.format(Locale.ROOT, "%02d:%02d:%s", totalHours, minutes, secondText)
            }
            if (safeSeconds >= secondsPerMinute) {
                return String.format(Locale.ROOT, "%02d:%s", minutes, secondText)
            }
            return "00:$secondText"
        }

        /**
         * The time left on a compact card and in a canceled record
         * (WORKSPACE-MINI-008): one decimal under 10 s, then whole units with
         * the rest dropped. Port of iOS `compactTimeLeftText`.
         */
        fun compactTimeLeftText(seconds: Double): String {
            val safeSeconds = nonNegative(seconds)
            if (safeSeconds < 10) return String.format(Locale.ROOT, "%.1fs", roundedUp(safeSeconds * 10) / 10)

            val total = safeSeconds.toLong()
            if (total < 60) return "${total}s"
            if (total < 3_600) return String.format(Locale.ROOT, "%02d:%02d", total / 60, total % 60)
            if (total < 86_400) {
                return String.format(Locale.ROOT, "%02d:%02d:%02d", total / 3_600, total % 3_600 / 60, total % 60)
            }

            var remainder = total
            return COMPACT_UNITS.mapNotNull { (unitSeconds, label) ->
                val count = remainder / unitSeconds
                remainder %= unitSeconds
                if (count > 0) "$count$label" else null
            }.take(2).joinToString(" ")
        }

        private val COMPACT_UNITS =
            listOf(31_536_000L to "y", 2_592_000L to "mo", 86_400L to "d", 3_600L to "h", 60L to "m")

        private const val TIME_LEFT_TOLERANCE = 0.000_001

        private fun nonNegative(seconds: Double): Double =
            if (!seconds.isFinite() || seconds < TIME_LEFT_TOLERANCE) 0.0 else seconds

        private fun formattedClockSeconds(seconds: Double): String {
            if (abs(seconds.swiftRounded() - seconds) < 0.0001) {
                return String.format(Locale.ROOT, "%02d", seconds.swiftRounded().toLong())
            }

            val wholeSeconds = seconds.toLong()
            val milliseconds = ((seconds - wholeSeconds) * 1_000).swiftRounded().toLong()

            if (milliseconds == 1_000L) {
                return String.format(Locale.ROOT, "%02d", wholeSeconds + 1)
            }
            return String.format(Locale.ROOT, "%02d.%03d", wholeSeconds, milliseconds)
        }

        private fun trimmedMilliseconds(seconds: Double): String {
            val raw = String.format(Locale.ROOT, "%.3f", (seconds * 1_000).swiftRounded() / 1_000)
            return raw.replace(Regex("(\\.\\d*?[1-9])0+$|\\.0+$"), "$1")
        }

        private fun shortSecondsText(seconds: Double): String {
            if (abs(seconds.swiftRounded() - seconds) < TIME_LEFT_TOLERANCE) {
                return "${seconds.swiftRounded().toLong()}s"
            }
            return "${trimmedMilliseconds(seconds)}s"
        }

        private fun formatDatePrefix(years: Long, months: Long, days: Long, timeText: String): String {
            val prefixParts = ArrayList<String>()
            if (years > 0) prefixParts.add("${years}y")
            if (months > 0) prefixParts.add("${months}mo")
            if (days > 0) prefixParts.add("${days}d")
            val prefix = prefixParts.joinToString(" ")
            return if (prefix.isEmpty()) timeText else "$prefix $timeText"
        }
    }
}
