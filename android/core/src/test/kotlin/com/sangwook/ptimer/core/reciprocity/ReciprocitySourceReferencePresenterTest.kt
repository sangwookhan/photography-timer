// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.core.reciprocity

import com.sangwook.ptimer.core.catalog.LaunchPresetFilmCatalogV2
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ReciprocitySourceReferencePresenterTest {

    private fun exposureRow(metered: Double, stopDelta: Double, colorFilter: String) =
        ReciprocitySourceEvidenceRow(
            meteredExposure = MeteredExposureSelector(
                kind = MeteredExposureSelectorKind.exactSeconds,
                exactSeconds = metered,
            ),
            adjustments = listOf(
                ReciprocityAdjustment(
                    kind = ReciprocityAdjustmentKind.exposure,
                    exposure = ExposureAdjustment(
                        kind = ExposureAdjustmentKind.stopDelta,
                        stopDelta = StopDeltaAdjustment(stopDelta),
                    ),
                ),
                ReciprocityAdjustment(
                    kind = ReciprocityAdjustmentKind.colorFilter,
                    colorFilter = ColorFilterRecommendation(colorFilter),
                ),
            ),
        )

    private fun velviaLikeProfile() = ReciprocityProfile(
        id = "velvia",
        name = "Velvia 50",
        source = ReciprocitySourceProvenance(
            kind = ReciprocitySourceKind.manufacturerPublished,
            authority = ReciprocityAuthority.official,
            publisher = "Fujifilm",
        ),
        rules = listOf(
            ReciprocityRule(
                kind = ReciprocityRuleKind.formula,
                formula = FormulaReciprocityRule(
                    formula = ReciprocityFormula(
                        formulaFamily = FormulaFamily.modifiedSchwarzschild,
                        exponent = 1.1821,
                        noCorrectionThroughSeconds = 1.0,
                    ),
                ),
            ),
        ),
        sourceEvidence = listOf(
            exposureRow(4.0, 0.33, "5M"),
            exposureRow(8.0, 0.5, "7.5M"),
            exposureRow(16.0, 0.67, "10M"),
            exposureRow(32.0, 1.0, "12.5M"),
            ReciprocitySourceEvidenceRow(
                meteredExposure = MeteredExposureSelector(
                    kind = MeteredExposureSelectorKind.exactSeconds,
                    exactSeconds = 64.0,
                ),
                adjustments = listOf(
                    ReciprocityAdjustment(
                        kind = ReciprocityAdjustmentKind.warning,
                        warning = ReciprocityWarning(
                            ReciprocityWarningSeverity.notRecommended,
                            "64 sec is not recommended.",
                        ),
                    ),
                ),
            ),
        ),
    )

    @Test
    fun colorCorrectionValuesStayTiedToMeteredExposureAsSubLines() {
        val result = ReciprocitySourceReferencePresenter.rows(velviaLikeProfile())

        assertEquals(
            listOf(
                Triple("<= 1s", "No correction range", null),
                Triple("4s", "+0.33 stops", "5M"),
                Triple("8s", "+0.5 stops", "7.5M"),
                Triple("16s", "+0.67 stops", "10M"),
                Triple("32s", "+1 stop", "12.5M"),
            ),
            result.sourceReference.map(::texts),
        )
        assertEquals(
            listOf(Triple("01:04 (64s)", "Not recommended", null)),
            result.guidanceBoundary.map(::texts),
        )
    }

    /** Source tables use the exposure time notation (EXPOSURE-065, 068). */
    @Test
    fun sourceReferenceRowsUseOneNotation() {
        val triX = sourceReference("kodak-tri-x-400")
        assertEquals(Triple("<= 1/10 (0.100s)", "No correction range", null), triX.first())
        assertEquals(Triple("01:40 (100s)", "+3 stops · 20:00 (1200s)", "-30% development"), triX.last())
        assertTrue("$triX", triX.any { it.second == "≈03:20 (200s)" })

        // Times that a bound or a published value may hold.
        val profile = velviaLikeProfile().copy(
            rules = listOf(
                ReciprocityRule(
                    kind = ReciprocityRuleKind.formula,
                    formula = FormulaReciprocityRule(
                        formula = ReciprocityFormula(
                            formulaFamily = FormulaFamily.modifiedSchwarzschild,
                            exponent = 1.3,
                            noCorrectionThroughSeconds = 0.5,
                        ),
                    ),
                ),
            ),
            sourceEvidence = listOf(
                correctedTimeRow(0.1, 0.1),
                correctedTimeRow(10.0, 13.5),
                correctedTimeRow(20.0, 34.0, isApproximate = true),
            ),
        )
        assertEquals(
            listOf(
                "<= 1/2 (0.500s)" to "No correction range",
                "1/10 (0.100s)" to "1/10 (0.100s)",
                "10s" to "13.5s",
                "20s" to "≈34s",
            ),
            ReciprocitySourceReferencePresenter.rows(profile).sourceReference.map { it.metered.plainText to it.value.plainText },
        )

        // A bound just under a round value reads as a strict limit.
        assertEquals("< 02:00 (120s)", sourceReference("fujifilm-acros-ii").first().first)
    }

    private fun sourceReference(filmId: String) =
        ReciprocitySourceReferencePresenter
            .rows(LaunchPresetFilmCatalogV2.films.first { it.id == filmId }.profiles.first())
            .sourceReference
            .map(::texts)

    private fun texts(row: ReciprocityReferenceRow) = Triple(row.metered.plainText, row.value.plainText, row.belowNote)

    private fun correctedTimeRow(metered: Double, corrected: Double, isApproximate: Boolean = false) =
        ReciprocitySourceEvidenceRow(
            meteredExposure = MeteredExposureSelector(MeteredExposureSelectorKind.exactSeconds, exactSeconds = metered),
            adjustments = listOf(
                ReciprocityAdjustment(
                    kind = ReciprocityAdjustmentKind.exposure,
                    exposure = ExposureAdjustment(
                        kind = ExposureAdjustmentKind.correctedTime,
                        correctedTime = CorrectedTimeMapping(metered, corrected, isApproximate),
                    ),
                ),
            ),
        )

    @Test
    fun stopDeltaPluralizationMatchesIos() {
        // 1 stop is singular; everything else is "stops".
        val rows = ReciprocitySourceReferencePresenter.rows(velviaLikeProfile()).sourceReference
        assertEquals("+1 stop", rows.first { it.metered.plainText == "32s" }.value.plainText)
        assertEquals("+0.5 stops", rows.first { it.metered.plainText == "8s" }.value.plainText)
    }

    @Test
    fun profileWithoutSourceEvidenceProducesMinimalNoCorrectionRowOnly() {
        // An official profile with no published sourceEvidence still
        // surfaces its no-correction boundary as a minimal Source
        // reference row; it never gets a Guidance boundary row since
        // that only comes from published stop-signal evidence.
        val profile = velviaLikeProfile().copy(sourceEvidence = emptyList())
        val result = ReciprocitySourceReferencePresenter.rows(profile)
        assertEquals(1, result.sourceReference.size)
        assertEquals("No correction range", result.sourceReference[0].value.plainText)
        assertTrue(result.guidanceBoundary.isEmpty())
    }
}
