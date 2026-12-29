// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.timer

import com.sangwook.ptimer.app.vm.TimerCardState
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation

/**
 * What a timer was started from and how long it runs: `Corrected Exposure` and
 * `1/3 (0.289s)`. The time always comes from the exact duration, never from
 * the stored text, so a timer saved in an earlier notation shows the current
 * one while its record stays as written (EXPOSURE-069).
 */
data class TimerExposureLine(
    /** The canonical source name; surfaces localize it. */
    val source: String,
    val notation: ExposureTimeNotation,
) {
    val plainText: String get() = "$source ${notation.fullText}"
}

// Canonical exposure-source tokens captured in TimerIdentity.subtitle
// (CalculatorController.identity). The stored subtitle stays canonical so old
// and new records render alike.
private val TIMER_SOURCE_TOKENS =
    listOf("Calculated", "Adjusted Exposure", "Corrected Exposure", "Target Exposure")

/** The canonical source token a timer subtitle starts with, or null. */
internal fun timerSubtitleSource(subtitle: String): String? =
    TIMER_SOURCE_TOKENS.firstOrNull { subtitle.startsWith("$it ") }

/** The timer's total time, or null without a usable duration. */
fun TimerCardState.totalTime(): ExposureTimeNotation? =
    durationSeconds.takeIf { it.isFinite() && it > 0 }?.let { ExposureTimeNotation.of(it) }

/** Null when the source or the duration is unknown; the stored text then stays as it is. */
fun TimerCardState.exposureLine(): TimerExposureLine? {
    val source = timerSubtitleSource(identity.subtitle) ?: return null
    return totalTime()?.let { TimerExposureLine(source, it) }
}

/** The line as plain text, for notifications. */
fun TimerCardState.exposureText(): String = exposureLine()?.plainText ?: identity.subtitle
