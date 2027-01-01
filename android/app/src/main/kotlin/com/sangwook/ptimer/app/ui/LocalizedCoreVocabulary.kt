// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui

import android.content.res.Resources
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import com.sangwook.ptimer.R
import com.sangwook.ptimer.app.notify.TimerAlertWords
import com.sangwook.ptimer.app.timer.timerTitle
import com.sangwook.ptimer.core.reciprocity.CustomProfileSourceType

// Display-boundary localization for canonical English vocabulary produced by
// the pure-Kotlin core (which has no Android resource access). Core keeps
// emitting locale-stable English; these resolvers map the known canonical
// values to string resources at render time and pass unknown values through
// unchanged. Semantic state, persistence, comparisons, and ordering never
// see a localized string (PTIMER-192/194 safety).

/** Resource for a canonical core vocabulary string; null → no mapping, render as-is. */
@StringRes
internal fun coreVocabularyRes(text: String): Int? = when (text) {
    // Confidence short labels (ReciprocityConfidencePresentationMapper.shortLabel)
    "Formula-derived" -> R.string.recip_value_formula_derived
    "Table-derived" -> R.string.recip_value_table_derived
    "No correction" -> R.string.recip_value_no_correction
    "No quantified prediction" -> R.string.recip_value_no_quantified_prediction
    "Outside guidance" -> R.string.recip_value_outside_guidance
    // Source / calculation model labels (ReciprocityDetailsPresenter)
    "Manufacturer formula" -> R.string.recip_value_manufacturer_formula
    "Manufacturer table" -> R.string.recip_value_manufacturer_table
    "Manufacturer range guidance" -> R.string.recip_value_manufacturer_range_guidance
    "Manufacturer limited guidance" -> R.string.recip_value_manufacturer_limited_guidance
    "Limited guidance" -> R.string.recip_value_limited_guidance
    "Guarded formula" -> R.string.recip_value_guarded_formula
    "App-derived guarded formula" -> R.string.recip_value_app_derived_guarded_formula
    "Unsupported" -> R.string.recip_value_unsupported
    "User-defined" -> R.string.recip_value_user_defined
    // Custom-profile source classifications (CustomProfileSourceType.displayLabel)
    "Personal test" -> R.string.recip_value_personal_test
    "Community reference" -> R.string.recip_value_community_reference
    "Unknown source" -> R.string.recip_value_unknown_source
    // Fitted-formula quality labels (CustomTableFittedFormula.FitQuality.displayLabel)
    "Good fit" -> R.string.cf_fit_good
    "Borderline fit" -> R.string.cf_fit_borderline
    "Poor fit" -> R.string.cf_fit_poor
    // Fitted-formula guard warning (CustomTableFittedFormula.Outcome.Unavailable)
    "The fitted formula would shorten exposure with the current table boundaries. " +
        "Raise no correction or add a lower-range anchor. The table remains your reliable calculation." ->
        R.string.cf_fit_shorten_warning
    // Canonical user-facing guidance prose carried by the launch catalog.
    // Source titles, URLs, and raw source values never match these exact keys.
    "Longer exposures: test under your conditions." -> R.string.recip_guidance_longer_exposures
    "Official sheet found, but no reciprocity correction data was found." ->
        R.string.recip_note_official_sheet_no_data
    // Authority labels (ReciprocityDetailsPresenter subtitle)
    "Official guidance" -> R.string.recip_value_official_guidance
    "Unofficial practical" -> R.string.recip_value_unofficial_practical
    // Details values
    "Reciprocity Details" -> R.string.recip_details_title
    "No official quantified prediction is available beyond this range." ->
        R.string.recip_detail_no_official_beyond_range
    else -> null
}

/** Localized form of a core-produced display string; unmapped values pass through. */
@Composable
internal fun localizedCoreText(text: String): String =
    coreVocabularyRes(text)?.let { stringResource(it) } ?: text

/**
 * Details subtitle is "film name · label" where only the trailing label
 * (authority or model name) can be vocabulary; the film name never localizes.
 */
@Composable
internal fun localizedDetailsSubtitle(subtitle: String): String {
    val sep = " · "
    val idx = subtitle.lastIndexOf(sep)
    if (idx < 0) return subtitle
    val res = coreVocabularyRes(subtitle.substring(idx + sep.length)) ?: return subtitle
    return subtitle.substring(0, idx) + sep + stringResource(res)
}

/** Display label for a canonical timer exposure-source token; null → unmapped. */
@StringRes
internal fun timerSourceRes(source: String): Int? = when (source) {
    "Calculated" -> R.string.timer_source_calculated
    "Adjusted Exposure" -> R.string.timer_source_adjusted
    "Exposure without ND" -> R.string.timer_source_without_nd
    // iOS labels the corrected-exposure timer basis "Reciprocity" (PTIMER-183).
    "Corrected Exposure" -> R.string.shooting_reciprocity
    "Target Exposure" -> R.string.timer_source_target
    else -> null
}

/** Canonical no-film cue captured in TimerIdentity (CalculatorController.identity). */
internal const val NO_FILM_SENTINEL = "No film"

/** Film cue with the canonical "No film" sentinel localized. */
@Composable
internal fun localizedFilmName(filmName: String): String =
    if (filmName == NO_FILM_SENTINEL) stringResource(R.string.no_film) else filmName

/** Timer title ("camera · film") with a trailing "No film" cue localized. */
@Composable
internal fun localizedTimerTitle(title: String): String =
    timerTitle(title, stringResource(R.string.no_film))

/** Words for the timer notifications. Read when one is made, so it follows the language in use then. */
internal fun timerAlertWords(resources: Resources) = TimerAlertWords(
    noFilm = resources.getString(R.string.no_film),
    sourceName = { source ->
        // The list's English for this source is "Reciprocity"; a notification keeps "Corrected Exposure".
        val name = if (source == "Corrected Exposure") R.string.notif_source_corrected else timerSourceRes(source)
        name?.let(resources::getString) ?: source
    },
    ongoing = { clock, count ->
        if (count == 1) {
            resources.getString(R.string.notif_ongoing_one, clock)
        } else {
            resources.getString(R.string.notif_ongoing_many, clock, count.toString())
        }
    },
)

/** Display label for a custom-profile source classification. */
@Composable
internal fun localizedSourceTypeLabel(type: CustomProfileSourceType): String =
    coreVocabularyRes(type.displayLabel)?.let { stringResource(it) } ?: type.displayLabel
