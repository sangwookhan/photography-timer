// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import com.sangwook.ptimer.app.vm.CustomFilmEditingPresenter
import com.sangwook.ptimer.core.customfilm.CustomFilmBuilder
import com.sangwook.ptimer.core.customfilm.CustomFilmDurationParser
import com.sangwook.ptimer.core.customfilm.CustomFormulaFilmInput
import com.sangwook.ptimer.core.customfilm.CustomTableFilmInput
import com.sangwook.ptimer.core.customfilm.CustomTableFittedFormula
import org.junit.Assert.assertEquals
import org.junit.Test

class CustomFilmEditorTextTest {
    private fun seconds(text: String): Double =
        (CustomFilmDurationParser.parse(text) as CustomFilmDurationParser.ParsedDuration.Seconds).value

    private fun formula(noCorrection: Double = 1.0, through: Double? = null, a: Double = 1.0, b: Double = 0.0) =
        CustomFormulaFilmInput(
            filmLabel = "Film", profileName = "Film", iso = 100,
            coefficientSeconds = a, referenceMeteredTimeSeconds = 1.0, exponent = 1.3, offsetSeconds = b,
            noCorrectionThroughSeconds = noCorrection, sourceRangeThroughSeconds = through,
        )

    /** Saving and reopening fills the fields with input text, not the notation (EXPOSURE-066). */
    @Test
    fun editableFieldsKeepParseableText() {
        for ((typed, reopened) in listOf("200" to "200", "5m" to "300")) {
            val film = CustomFilmBuilder.buildFormulaFilm(
                formula(noCorrection = seconds("0.0687"), through = seconds(typed), a = 3.0), "film", "profile",
            )!!
            val draft = CustomFilmEditingPresenter.customFilmDraft(listOf(film), film.id)!!
            assertEquals("0.0687", draft.noCorrection)
            assertEquals(seconds("0.0687"), seconds(draft.noCorrection), 0.0)
            assertEquals(reopened, draft.sourceThrough)
            assertEquals(seconds(typed), seconds(draft.sourceThrough), 0.0)
        }

        val anchors = listOf("5" to "8", "200" to "600", "2000" to "9000")
        val table = CustomFilmBuilder.buildTableFilm(
            CustomTableFilmInput(
                "Film", "Film", 100, anchors.map { seconds(it.first) to seconds(it.second) }, seconds("0.0687"),
            ),
            "table", "table-profile",
        )!!
        val draft = CustomFilmEditingPresenter.customFilmDraft(listOf(table), table.id)!!
        assertEquals("0.0687", draft.noCorrection)
        assertEquals(anchors, draft.anchors)
    }

    /** Formula terms and equations are not exposure times (EXPOSURE-066). */
    @Test
    fun formulaTermsAreUnchanged() {
        assertEquals("Tc = Tm^1.3", CustomFilmEditingPresenter.calculationBasis(formula()))
        assertEquals("Tc = 0.5 × Tm^1.3 + 200s", CustomFilmEditingPresenter.calculationBasis(formula(a = 0.5, b = 200.0)))

        val film = CustomFilmBuilder.buildFormulaFilm(formula(a = 90.0, b = 0.5), "film", "profile")!!
        val draft = CustomFilmEditingPresenter.customFilmDraft(listOf(film), film.id)!!
        assertEquals(listOf("90", "1", "1.3", "0.5"), listOf(draft.tc0, draft.tm0, draft.exponent, draft.offset))
        assertEquals("91", adjustValue(draft.tc0, 1.0))
        assertEquals("0.4", adjustValue("0.5", -0.1))

        val fit = CustomFilmEditingPresenter.previewTableFit(
            CustomTableFilmInput("Film", "Film", 100, listOf(5.0 to 8.0, 200.0 to 600.0, 2000.0 to 9000.0), 0.5),
        ) as CustomTableFittedFormula.Outcome.Available
        assertEquals(
            listOf("1.2098", "1.1723", "0.0"),
            listOf(fit.formula.coefficientSeconds, fit.formula.exponent, fit.formula.offsetSeconds).map(::fitNum),
        )
    }
}
