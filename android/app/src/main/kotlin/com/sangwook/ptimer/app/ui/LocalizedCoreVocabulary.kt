// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui

import android.content.res.Resources
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalResources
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
    // Confidence short labels with a source prefix
    "Secondary no correction" -> R.string.recip_value_secondary_no_correction
    "Secondary limited guidance" -> R.string.recip_value_secondary_limited_guidance
    "Secondary formula" -> R.string.recip_value_secondary_formula
    "Secondary table" -> R.string.recip_value_secondary_table
    "Archival no correction" -> R.string.recip_value_archival_no_correction
    "Archival limited guidance" -> R.string.recip_value_archival_limited_guidance
    "Archival formula" -> R.string.recip_value_archival_formula
    "Archival table" -> R.string.recip_value_archival_table
    "Custom no correction" -> R.string.recip_value_custom_no_correction
    "Custom limited guidance" -> R.string.recip_value_custom_limited_guidance
    "Custom formula" -> R.string.recip_value_custom_formula
    "Custom table" -> R.string.recip_value_custom_table
    // Remaining source, calculation and authority labels
    "Manufacturer graph" -> R.string.recip_value_manufacturer_graph
    "Community guidance" -> R.string.recip_value_community_guidance
    "Unknown" -> R.string.recip_value_unknown
    "User-supplied" -> R.string.recip_value_user_supplied
    "Table lookup" -> R.string.recip_value_table_lookup
    "Log-log table interpolation" -> R.string.recip_value_log_log_interpolation
    // Reciprocity model names
    "App formula" -> R.string.recip_model_app_formula
    "App-derived formula" -> R.string.recip_model_app_derived_formula
    "Official table" -> R.string.recip_model_official_table
    "Graph table" -> R.string.recip_model_graph_table
    // Details table values (ReciprocitySourceReferencePresenter)
    "No correction range" -> R.string.recip_row_no_correction_range
    "Source data through" -> R.string.recip_row_source_data_through
    "Not recommended" -> R.string.recip_row_not_recommended
    // Legend lines (ReciprocityDetailsLegendPresenter)
    "Warning: Not recommended marks a manufacturer stop-signal." -> R.string.recip_legend_not_recommended
    "Development adjustment: Dev -10% means adjust development time by -10%." ->
        R.string.recip_legend_development
    // Status sentences (ReciprocityDetailsPresenter.statusDetail)
    "Current input is beyond the manufacturer source range. " +
        "The corrected value is a formula prediction past the published reference." ->
        R.string.recip_detail_beyond_manufacturer_range
    "Current input is outside manufacturer guidance. " +
        "The corrected value is a formula prediction outside the supported range." ->
        R.string.recip_detail_outside_manufacturer_guidance
    "Current input is outside the supported range and no quantified corrected point is available." ->
        R.string.recip_detail_outside_supported_range
    "Current input is beyond the published source table. " +
        "The corrected value is extrapolated past the official anchors." ->
        R.string.recip_detail_beyond_source_table
    "Current input is beyond this table's source range. " +
        "The corrected value is extrapolated past the last community table anchor." ->
        R.string.recip_detail_beyond_community_table
    "Current input is beyond this table's source range. " +
        "The corrected value is extrapolated past the last table anchor." ->
        R.string.recip_detail_beyond_table
    // Reasons for no fitted formula (CustomTableFittedFormula.messageFor)
    "Add at least two anchors to fit a formula." -> R.string.cf_fit_needs_two_anchors
    "Anchor times must be positive to fit a formula." -> R.string.cf_fit_needs_positive_times
    "Anchors must span more than one metered time." -> R.string.cf_fit_needs_different_times
    "These anchors do not produce a usable formula." -> R.string.cf_fit_unusable
    else -> null
}

private val stopDelta = Regex("""([+-]\d+(?:\.\d+)?) (stops?)( · )?""")
private val colorCorrection = Regex("""Color correction (\S+)""")
private val developmentAdjustment = Regex("""Development adjustment (.+)""")
private val colorLegend = Regex("""Color correction: (.+) = (color-compensating )?(\w+) filtration\.""")
private val manufacturerGuidance = Regex("""Manufacturer guidance: (.+) (Current input is .+)""")
private val namedOfficialTable = Regex("""Official (\S+) table""")

@StringRes
private fun legendColorRes(color: String): Int? = when (color) {
    "magenta" -> R.string.recip_legend_color_magenta
    "green" -> R.string.recip_legend_color_green
    "blue" -> R.string.recip_legend_color_blue
    "yellow" -> R.string.recip_legend_color_yellow
    "cyan" -> R.string.recip_legend_color_cyan
    "red" -> R.string.recip_legend_color_red
    "color" -> R.string.recip_legend_color_other
    else -> null
}

/** Core text that carries a value, which stays as it is; null → not such a text. */
private fun coreTextWithValue(resources: Resources, text: String): String? {
    stopDelta.matchEntire(text)?.destructured?.let { (value, unit, separator) ->
        val format = if (unit == "stop") R.string.target_stop_format else R.string.target_stops_format
        return resources.getString(format, value) + separator
    }
    colorCorrection.matchEntire(text)?.destructured?.let { (filter) ->
        return resources.getString(R.string.recip_row_color_correction, filter)
    }
    developmentAdjustment.matchEntire(text)?.destructured?.let { (instruction) ->
        return resources.getString(R.string.recip_row_development_adjustment, instruction)
    }
    colorLegend.matchEntire(text)?.destructured?.let { (filter, compensating, color) ->
        val colorName = legendColorRes(color) ?: return null
        val format =
            if (compensating.isEmpty()) R.string.recip_legend_color_filter else R.string.recip_legend_color_compensating_filter
        return resources.getString(format, filter, resources.getString(colorName))
    }
    // The manufacturer's own sentence stays in its language.
    manufacturerGuidance.matchEntire(text)?.destructured?.let { (original, status) ->
        val statusRes = coreVocabularyRes(status) ?: return null
        return resources.getString(R.string.recip_detail_manufacturer_guidance, original, resources.getString(statusRes))
    }
    namedOfficialTable.matchEntire(text)?.destructured?.let { (manufacturer) ->
        return resources.getString(R.string.recip_model_named_official_table, manufacturer)
    }
    return null
}

/** Localized form of a core-produced display string; unmapped values pass through. */
@Composable
internal fun localizedCoreText(text: String): String =
    coreVocabularyRes(text)?.let { stringResource(it) } ?: coreTextWithValue(LocalResources.current, text) ?: text

/**
 * Details subtitle is "film name · label" where only the trailing label
 * (authority or model name) can be vocabulary; the film name never localizes.
 */
@Composable
internal fun localizedDetailsSubtitle(subtitle: String): String {
    val sep = " · "
    val idx = subtitle.lastIndexOf(sep)
    if (idx < 0) return subtitle
    return subtitle.substring(0, idx) + sep + localizedCoreText(subtitle.substring(idx + sep.length))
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
