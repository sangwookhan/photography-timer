// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import com.sangwook.ptimer.app.vm.CustomFilmEditingPresenter
import com.sangwook.ptimer.core.customfilm.CustomFilmBuilder
import com.sangwook.ptimer.core.customfilm.CustomFilmDurationParser
import com.sangwook.ptimer.core.customfilm.CustomFormulaFilmInput
import com.sangwook.ptimer.core.customfilm.CustomTableFilmInput
import com.sangwook.ptimer.core.customfilm.CustomTableFittedFormula
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.exposure.ExposureTimePhrase
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Test
import org.w3c.dom.Element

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
            listOf("1.2099", "1.1724", "0.0"),
            listOf(fit.formula.coefficientSeconds, fit.formula.exponent, fit.formula.offsetSeconds).map(::fitNum),
        )

        // The formula editor made from this fit shows the same numbers.
        val made = CustomFilmBuilder.buildFormulaFilm(
            formula(a = fit.formula.coefficientSeconds).copy(exponent = fit.formula.exponent), "made", "profile",
        )!!
        val madeDraft = CustomFilmEditingPresenter.customFilmDraft(listOf(made), made.id)!!
        assertEquals(
            listOf(madeDraft.tc0, madeDraft.exponent),
            listOf(fit.formula.coefficientSeconds, fit.formula.exponent).map(::fitNum),
        )
    }

    /** The sign follows the rounded number, so zero has none. */
    @Test
    fun aStopErrorThatRoundsToZeroHasNoSign() {
        assertEquals(
            listOf("0.00", "0.00", "0.00", "0.00", "+0.01", "-0.01", "-12.34"),
            listOf(0.0, -0.0, 0.0049, -0.0049, 0.0051, -0.0051, -12.34).map(::signedStops),
        )
    }

    private fun strings(dir: String): Map<String, String> {
        val document = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File("src/main/res/$dir/strings.xml"))
        val nodes = document.getElementsByTagName("string")
        return (0 until nodes.length).map { nodes.item(it) as Element }.associate { it.getAttribute("name") to it.textContent }
    }

    /** The summaries follow the one notation (EXPOSURE-065). */
    @Test
    fun editorSummariesUseOneNotation() {
        assertEquals("1/2 (0.500s)", durationPhrase("0.5").plainText)
        assertEquals("1/15 (0.069s)", durationPhrase("0.0687").plainText)
        assertEquals("0s", durationPhrase("0").plainText)
        assertEquals("03:20 (200s)", durationPhrase("200", "Unlimited").plainText)
        assertEquals("05:00 (300s)", durationPhrase("5m", "Unlimited").plainText)

        fun sentence(dir: String, name: String, seconds: Double) =
            ExposureTimePhrase.inSentence(strings(dir).getValue(name), ExposureTimeNotation.of(seconds)).plainText
        assertEquals("1/10 (0.100s) · auto", sentence("values", "cf_no_correction_auto_fmt", 0.1))
        assertEquals("1s · auto", sentence("values", "cf_no_correction_auto_fmt", 1.0))
        assertEquals("Through 03:20 (200s) · last anchor", sentence("values", "cf_source_range", 200.0))
        assertEquals("1/10 (0.100s) · 자동", sentence("values-ko", "cf_no_correction_auto_fmt", 0.1))
        assertEquals("03:20 (200s)까지 · 마지막 앵커", sentence("values-ko", "cf_source_range", 200.0))

        val korean = ExposureTimePhrase.inSentence(strings("values-ko").getValue("cf_source_range"), ExposureTimeNotation.of(200.0))
        assertEquals(listOf("03:20 (200s)까지", " · 마지막 앵커"), korean.splitBeforeNote().map { it.plainText })
        assertEquals(listOf("a · b"), durationPhrase("a · b").splitBeforeNote().map { it.plainText })
    }

    @Test
    fun unreadableEditorInputIsShownAsTyped() {
        for (typed in listOf("abc", "1/2", "-5", "-5m", "3m 20s")) {
            assertEquals(ExposureTimePhrase(typed), durationPhrase(" $typed ", "Unlimited"))
        }
        val unlimited = strings("values-ko").getValue("cf_unlimited")
        assertEquals(ExposureTimePhrase("제한 없음"), durationPhrase("unlimited", unlimited))
        // No correction does not accept it.
        assertEquals(ExposureTimePhrase("Unlimited"), durationPhrase("Unlimited"))
    }
}
