// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.core.reciprocity

import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.exposure.ExposureTimePhrase
import com.sangwook.ptimer.core.exposure.ExposureTimePhrase.Part
import java.util.Locale
import kotlin.math.abs
import kotlin.math.ceil

/**
 * One row of the reciprocity Details "Source reference" / "Guidance boundary"
 * table: the metered exposure on the left, the published correction on the
 * right, with an optional indented sub-line (color filter or development note).
 * The sub-line keeps each value tied to its metered exposure rather than a
 * context-free flat list.
 */
data class ReciprocityReferenceRow(
    val metered: ExposureTimePhrase,
    val value: ExposureTimePhrase,
    val belowNote: String? = null,
)

/**
 * Builds the reciprocity Details "Source reference" table and "Guidance
 * boundary" rows from a profile's source-evidence rows plus its no-correction
 * band. Faithful port of iOS `FilmModeDetailsReferencePresenter`'s
 * source-evidence sections + `ReciprocitySourceEvidenceClassifier`.
 *
 * Formula/table source-reference sections appear only when the profile
 * publishes source evidence; limited-guidance profiles use their threshold
 * and qualitative guidance rules for the separate "Reference" section.
 * Formula-only catalog entries (HP5, Pan F …) keep the lean layout with no
 * reference table, matching iOS.
 */
object ReciprocitySourceReferencePresenter {
    data class Result(
        val reference: List<ReciprocityReferenceRow>,
        val sourceReference: List<ReciprocityReferenceRow>,
        val guidanceBoundary: List<ReciprocityReferenceRow>,
    )

    fun rows(profile: ReciprocityProfile): Result {
        if (usesLimitedGuidance(profile)) {
            return Result(
                reference = limitedGuidanceReferenceRows(profile),
                sourceReference = emptyList(),
                guidanceBoundary = emptyList(),
            )
        }
        if (profile.sourceEvidence.isEmpty()) {
            // PTIMER-200 follow-up: official formula/table profiles without
            // published sourceEvidence (FP4 Plus, Phoenix 200/II, Delta
            // 3200, ...) never surfaced their no-correction boundary as
            // text at all -- only via the graph band color. A minimal
            // Source reference block gives them the same conceptual
            // spot (below the graph, above Sources) that evidence-backed
            // table models already use, instead of burying this in
            // Sources.
            return Result(
                reference = emptyList(),
                sourceReference = compactCalculationRows(profile),
                guidanceBoundary = emptyList(),
            )
        }

        // (sortValue, row); the no-correction band sorts first at 0.
        val sourceReference = mutableListOf<Pair<Double, ReciprocityReferenceRow>>()
        val guidanceBoundary = mutableListOf<ReciprocityReferenceRow>()

        noCorrectionBandRow(profile)?.let { sourceReference.add(0.0 to it) }

        for (row in profile.sourceEvidence) {
            val item = referenceItem(row.meteredExposure, row.adjustments) ?: continue
            if (isGuidanceBoundary(row)) {
                guidanceBoundary.add(item)
            } else {
                sourceReference.add(sortValue(row.meteredExposure) to item)
            }
        }

        return Result(
            reference = emptyList(),
            sourceReference = sourceReference.sortedBy { it.first }.map { it.second },
            guidanceBoundary = guidanceBoundary,
        )
    }

    private fun usesLimitedGuidance(profile: ReciprocityProfile): Boolean =
        profile.rules.any { it.kind == ReciprocityRuleKind.limitedGuidance }

    /**
     * Minimal "Source reference" rows for an official formula/table
     * profile with no published sourceEvidence, read straight from the
     * same noCorrectionThroughSeconds / sourceRangeThroughSeconds fields
     * the calculation already uses -- no new source data, no calculation
     * change. Empty for non-official authority, which keeps this scoped
     * to "official quantified" profiles.
     */
    private fun compactCalculationRows(profile: ReciprocityProfile): List<ReciprocityReferenceRow> {
        if (profile.source.authority != ReciprocityAuthority.official) return emptyList()
        val rows = mutableListOf<ReciprocityReferenceRow>()
        noCorrectionBandRow(profile)?.let { rows.add(it) }
        sourceRangeThroughSeconds(profile)?.let {
            rows.add(
                ReciprocityReferenceRow(
                    ExposureTimePhrase(ExposureTimeNotation.of(it)),
                    ExposureTimePhrase("Source data through"),
                ),
            )
        }
        return rows
    }

    private fun sourceRangeThroughSeconds(profile: ReciprocityProfile): Double? {
        for (rule in profile.rules) {
            when (rule.kind) {
                ReciprocityRuleKind.formula -> rule.formula?.let { return it.formula.sourceRangeThroughSeconds }
                ReciprocityRuleKind.tableInterpolation -> rule.tableInterpolation?.let { return it.sourceRangeThroughSeconds }
                ReciprocityRuleKind.threshold,
                ReciprocityRuleKind.limitedGuidance -> continue
            }
        }
        return null
    }

    private fun limitedGuidanceReferenceRows(profile: ReciprocityProfile): List<ReciprocityReferenceRow> {
        val rows = mutableListOf<ReciprocityReferenceRow>()
        for (rule in profile.rules) {
            when (rule.kind) {
                ReciprocityRuleKind.threshold ->
                    rule.threshold?.let { rows.add(limitedGuidanceThresholdRow(it.noCorrectionRange)) }
                ReciprocityRuleKind.limitedGuidance ->
                    rule.limitedGuidance?.let { rows.addAll(limitedGuidanceRuleRows(it)) }
                ReciprocityRuleKind.formula,
                ReciprocityRuleKind.tableInterpolation -> Unit
            }
        }
        return rows
    }

    private fun limitedGuidanceThresholdRow(range: ReciprocityTimeRange): ReciprocityReferenceRow {
        val lower = range.minimumSeconds
        val upper = range.maximumSeconds
        val metered = when {
            lower <= 0 && upper != null -> upperBound("<= ", upper)
            upper != null -> timeRange(lower, upper)
            else -> ExposureTimePhrase(Part.Words(">= "), bound(lower))
        }
        return ReciprocityReferenceRow(metered, ExposureTimePhrase("No correction"))
    }

    private fun limitedGuidanceRuleRows(rule: LimitedGuidanceReciprocityRule): List<ReciprocityReferenceRow> {
        val range = rule.appliesWhenMetered ?: return emptyList()
        val metered = meteredPhrase(
            MeteredExposureSelector(kind = MeteredExposureSelectorKind.range, range = range),
        )

        val colorRows = rule.adjustments.mapNotNull { adjustment ->
            if (adjustment.kind != ReciprocityAdjustmentKind.colorFilter) return@mapNotNull null
            val color = adjustment.colorFilter ?: return@mapNotNull null
            ReciprocityReferenceRow(
                metered = metered,
                value = ExposureTimePhrase("Color correction ${color.filterName}"),
                belowNote = color.note?.trim()?.takeIf { it.isNotEmpty() },
            )
        }
        if (colorRows.isNotEmpty()) return colorRows

        val notRecommended = rule.adjustments.any {
            it.kind == ReciprocityAdjustmentKind.warning &&
                it.warning?.severity == ReciprocityWarningSeverity.notRecommended
        }
        if (notRecommended) return listOf(ReciprocityReferenceRow(metered, ExposureTimePhrase("Not recommended")))

        val development = rule.adjustments.firstNotNullOfOrNull {
            if (it.kind == ReciprocityAdjustmentKind.development) it.development?.instruction else null
        }
        if (development != null) {
            return listOf(ReciprocityReferenceRow(metered, ExposureTimePhrase("Development adjustment $development")))
        }

        val note = rule.adjustments.firstNotNullOfOrNull {
            if (it.kind == ReciprocityAdjustmentKind.note) it.note?.text else null
        } ?: rule.notes.firstOrNull()
        return note?.let { listOf(ReciprocityReferenceRow(metered, ExposureTimePhrase(it))) }.orEmpty()
    }

    /** First rule's no-correction band as a "<= Xs · No correction range" row. */
    private fun noCorrectionBandRow(profile: ReciprocityProfile): ReciprocityReferenceRow? {
        for (rule in profile.rules) {
            when (rule.kind) {
                ReciprocityRuleKind.threshold ->
                    rule.threshold?.let { return thresholdBandRow(it.noCorrectionRange) }
                ReciprocityRuleKind.formula -> rule.formula?.let { r ->
                    if (r.formula.noCorrectionThroughSeconds > 0) {
                        return ReciprocityReferenceRow(
                            upperBoundLabel(r.formula.noCorrectionThroughSeconds),
                            ExposureTimePhrase("No correction range"),
                        )
                    }
                }
                ReciprocityRuleKind.tableInterpolation -> rule.tableInterpolation?.let { r ->
                    if (r.noCorrectionThroughSeconds > 0) {
                        return ReciprocityReferenceRow(
                            upperBoundLabel(r.noCorrectionThroughSeconds),
                            ExposureTimePhrase("No correction range"),
                        )
                    }
                }
                ReciprocityRuleKind.limitedGuidance -> Unit
            }
        }
        return null
    }

    private fun thresholdBandRow(range: ReciprocityTimeRange): ReciprocityReferenceRow {
        val lower = range.minimumSeconds
        val upper = range.maximumSeconds
        val metered = when {
            lower <= 0 && upper != null -> upperBoundLabel(upper)
            upper != null -> timeRange(lower, upper)
            else -> ExposureTimePhrase(Part.Words(">= "), bound(lower))
        }
        return ReciprocityReferenceRow(metered, ExposureTimePhrase("No correction range"))
    }

    /**
     * Upper-bound label: rules that sit one ε below a round value (e.g. Acros
     * II's 119.999999, used so the next stop fires at exactly 120 s) render as
     * strict "< 02:00 (120s)"; rules whose bound is the round value keep inclusive "<=".
     */
    private fun upperBoundLabel(upper: Double): ExposureTimePhrase {
        val ceiling = ceil(upper)
        val gap = ceiling - upper
        return if (gap > 0 && gap < 1e-3) upperBound("< ", ceiling) else upperBound("<= ", upper)
    }

    /** Mirrors iOS `compactReferenceColumns`. */
    private fun referenceItem(
        selector: MeteredExposureSelector,
        adjustments: List<ReciprocityAdjustment>,
    ): ReciprocityReferenceRow? {
        val metered = meteredPhrase(selector)
        val exposure = combinedExposureColumn(adjustments)

        val developmentText = adjustments.firstNotNullOfOrNull {
            if (it.kind == ReciprocityAdjustmentKind.development) it.development?.instruction else null
        }
        val colorText = adjustments.firstNotNullOfOrNull {
            if (it.kind == ReciprocityAdjustmentKind.colorFilter) it.colorFilter?.filterName else null
        }

        if (exposure != null) {
            // Development beats color correction when both exist on one entry
            // (deterministic; the launch catalog never mixes them). The note
            // renders on its own indented line below the row.
            return ReciprocityReferenceRow(metered, exposure, developmentText ?: colorText)
        }

        val notRecommended = adjustments.any {
            it.kind == ReciprocityAdjustmentKind.warning &&
                it.warning?.severity == ReciprocityWarningSeverity.notRecommended
        }
        if (notRecommended) return ReciprocityReferenceRow(metered, ExposureTimePhrase("Not recommended"))

        val noteText = adjustments.firstNotNullOfOrNull {
            if (it.kind == ReciprocityAdjustmentKind.note) it.note?.text else null
        }
        if (noteText != null) return ReciprocityReferenceRow(metered, ExposureTimePhrase(noteText))

        return null
    }

    /** Combined stop/multiplier · corrected-time cell (iOS `combinedExposureColumn`). */
    private fun combinedExposureColumn(adjustments: List<ReciprocityAdjustment>): ExposureTimePhrase? {
        var stopOrMultiplier: String? = null
        var corrected: ExposureTimeNotation? = null
        for (adjustment in adjustments) {
            if (adjustment.kind != ReciprocityAdjustmentKind.exposure) continue
            val exposure = adjustment.exposure ?: continue
            when (exposure.kind) {
                ExposureAdjustmentKind.correctedTime -> exposure.correctedTime?.let { mapping ->
                    corrected = ExposureTimeNotation.of(mapping.correctedSeconds, mapping.isApproximate)
                }
                ExposureAdjustmentKind.stopDelta ->
                    if (stopOrMultiplier == null) {
                        exposure.stopDelta?.let { stopOrMultiplier = formattedStopDelta(it.stopDelta) }
                    }
                ExposureAdjustmentKind.multiplier ->
                    if (stopOrMultiplier == null) {
                        exposure.multiplier?.let { stopOrMultiplier = "${trimNumber(it.factor)}x" }
                    }
            }
        }
        val parts = listOfNotNull(
            stopOrMultiplier?.let { Part.Words(if (corrected != null) "$it · " else it) },
            corrected?.let { Part.Time(it) },
        )
        return parts.takeIf { it.isNotEmpty() }?.let { ExposureTimePhrase(it) }
    }

    /** A range bound, where zero is a real value. */
    private fun bound(seconds: Double): Part = Part.Time(ExposureTimeNotation.entered(seconds))

    private fun upperBound(sign: String, seconds: Double) = ExposureTimePhrase(Part.Words(sign), bound(seconds))

    private fun timeRange(lower: Double, upper: Double) =
        ExposureTimePhrase(bound(lower), Part.Words("-"), bound(upper))

    private fun formattedStopDelta(value: Double): String {
        val absolute = abs(value)
        val sign = if (value >= 0) "+" else "-"
        val unit = if (abs(absolute - 1.0) < 1e-6) " stop" else " stops"
        return "$sign${trimNumber(absolute)}$unit"
    }

    private fun meteredPhrase(selector: MeteredExposureSelector): ExposureTimePhrase = when (selector.kind) {
        MeteredExposureSelectorKind.exactSeconds ->
            ExposureTimePhrase(ExposureTimeNotation.of(selector.exactSeconds ?: 0.0))
        MeteredExposureSelectorKind.range -> selector.range?.let { range ->
            range.maximumSeconds
                ?.let { timeRange(range.minimumSeconds, it) }
                ?: ExposureTimePhrase(bound(range.minimumSeconds), Part.Words("+"))
        } ?: ExposureTimePhrase("")
    }

    private fun sortValue(selector: MeteredExposureSelector): Double = when (selector.kind) {
        MeteredExposureSelectorKind.exactSeconds -> selector.exactSeconds ?: 0.0
        MeteredExposureSelectorKind.range -> selector.range?.minimumSeconds ?: 0.0
    }

    /** iOS `ReciprocitySourceEvidenceClassifier.isGuidanceBoundary`. */
    private fun isGuidanceBoundary(row: ReciprocitySourceEvidenceRow): Boolean {
        val hasNotRecommended = row.adjustments.any {
            it.kind == ReciprocityAdjustmentKind.warning &&
                it.warning?.severity == ReciprocityWarningSeverity.notRecommended
        }
        val hasExposure = row.adjustments.any { it.kind == ReciprocityAdjustmentKind.exposure }
        return hasNotRecommended && !hasExposure
    }

    /** Decimal with up to 2 fraction digits, trailing zeros stripped. */
    private fun trimNumber(value: Double): String {
        val s = String.format(Locale.ROOT, "%.2f", value)
        return s.trimEnd('0').trimEnd('.')
    }
}
