// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.timer

import com.sangwook.ptimer.app.vm.TimerCardState
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.timer.TimerIdentity
import kotlin.math.abs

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

/** What a record holds as its film name when it was started without film. */
private const val NO_FILM = "No film"

/** The canonical source token a timer subtitle starts with, or null. */
internal fun timerSubtitleSource(subtitle: String): String? =
    TIMER_SOURCE_TOKENS.firstOrNull { subtitle.startsWith("$it ") }

/** The timer's total time, or null without a usable duration. */
fun TimerCardState.totalTime(): ExposureTimeNotation? =
    durationSeconds.takeIf { it.isFinite() && it > 0 }?.let { ExposureTimeNotation.of(it) }

/** Null when the source or the duration is unknown; the stored text then stays as it is. */
fun TimerCardState.exposureLine(): TimerExposureLine? {
    val stored = timerSubtitleSource(identity.subtitle) ?: return null
    val source = when {
        stored != "Adjusted Exposure" -> stored
        // The stored text says Adjusted Exposure for a timer without film too.
        identity.filmName == NO_FILM -> "Calculated"
        identity.recordsFilmWithoutNd() -> "Exposure without ND"
        else -> stored
    }
    return totalTime()?.let { TimerExposureLine(source, it) }
}

/**
 * Whether a film timer's record shows that no ND contributed: the auxiliary
 * filters it lists account for its whole total (WORKSPACE-CARD-002). A record
 * without a filter list, as older timers may have, cannot tell.
 */
private fun TimerIdentity.recordsFilmWithoutNd(): Boolean {
    if (filmName == null) return false
    val total = ndStops ?: return false
    val auxiliary = filterSummary?.filter { it.itemKind?.isAuxiliary == true } ?: return false
    return abs(total - auxiliary.sumOf { it.contributedStops }) < 0.01
}

/** The line as plain text, for notifications. [sourceName] puts the canonical source in the app's language. */
fun TimerCardState.exposureText(sourceName: (String) -> String): String =
    exposureLine()?.let { it.copy(source = sourceName(it.source)).plainText } ?: identity.subtitle

/** A timer title ("camera · film") with [noFilm] in place of a trailing stored "No film". */
internal fun timerTitle(stored: String, noFilm: String): String =
    if (stored.endsWith(" · $NO_FILM")) stored.removeSuffix(NO_FILM) + noFilm else stored
