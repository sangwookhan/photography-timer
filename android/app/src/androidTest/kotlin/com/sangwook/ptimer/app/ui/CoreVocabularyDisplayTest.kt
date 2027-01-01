// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui

import android.content.res.Configuration
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.sangwook.ptimer.app.ui.details.ReciprocityDetailsScreen
import com.sangwook.ptimer.app.ui.shooting.FittedFormulaSection
import com.sangwook.ptimer.app.ui.shooting.ReferencePointsSection
import com.sangwook.ptimer.core.catalog.LaunchPresetFilmCatalogV2
import com.sangwook.ptimer.core.customfilm.CustomFilmReferencePointRow
import com.sangwook.ptimer.core.customfilm.CustomTableFittedFormula
import com.sangwook.ptimer.core.reciprocity.AlternateReciprocityModels
import com.sangwook.ptimer.core.reciprocity.ReciprocityCalculationPolicyEvaluator
import com.sangwook.ptimer.core.reciprocity.ReciprocityDetailsDisplayState
import com.sangwook.ptimer.core.reciprocity.ReciprocityDetailsPresenter
import com.sangwook.ptimer.core.reciprocity.ReciprocityProfile
import com.sangwook.ptimer.ui.theme.PTimerTheme
import java.util.Locale
import kotlin.math.ceil
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * L10N-010 and L10N-011: in Korean the film details and the fitted formula
 * keep only names, notation, and the catalog's own text in English. In
 * English every text stays the one the core makes.
 */
class CoreVocabularyDisplayTest {
    @get:Rule val rule = createComposeRule()

    private var language by mutableStateOf("ko")

    @Composable
    private fun Localized(content: @Composable () -> Unit) {
        val configuration = Configuration(LocalConfiguration.current).apply {
            setLocale(Locale.forLanguageTag(language))
        }
        val context = LocalContext.current.createConfigurationContext(configuration)
        CompositionLocalProvider(
            LocalConfiguration provides configuration,
            LocalContext provides context,
            LocalResources provides context.resources,
        ) { PTimerTheme { content() } }
    }

    private fun textNodes(): List<SemanticsNode> =
        rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.Text), useUnmergedTree = true)
            .fetchSemanticsNodes()

    private fun SemanticsNode.text() = config[SemanticsProperties.Text].joinToString("") { it.text }

    private class Case(val profile: ReciprocityProfile, val filmName: String, val state: ReciprocityDetailsDisplayState)

    private fun presetCases(): List<Case> = LaunchPresetFilmCatalogV2.films.flatMap { film ->
        AlternateReciprocityModels.modelPickerOrder(film.profiles.first(), film.id).flatMap { profile ->
            // Below, inside and past the published range.
            listOf(0.01, 2.0, 5_000.0).map { seconds ->
                val result = ReciprocityCalculationPolicyEvaluator().evaluate(profile, seconds)
                Case(profile, film.canonicalStockName, ReciprocityDetailsPresenter.make(film, profile, result, seconds))
            }
        }
    }

    /** What may stay English: names, the sources, and the notes the catalog carries. */
    private fun Case.catalogText(): List<String> {
        val adjustments = profile.sourceEvidence.flatMap { it.adjustments } +
            profile.rules.flatMap { it.limitedGuidance?.adjustments.orEmpty() }
        return listOfNotNull(
            filmName, state.equationText, state.sourceCitationText, state.sourceCitationLink,
            state.sourcePageUrl, state.downloadUrl, state.sourceNote,
        ) + adjustments.flatMap {
            listOfNotNull(
                it.warning?.message, it.note?.text, it.development?.instruction, it.colorFilter?.filterName, it.colorFilter?.note,
            )
        } + profile.notes + profile.rules.flatMap { it.limitedGuidance?.notes.orEmpty() } + profile.source.publisher.split(" ")
    }

    private fun Case.englishLeftIn(text: String): String? {
        var rest = text
        catalogText().filter { it.isNotBlank() }.sortedByDescending { it.length }.forEach { rest = rest.replace(it, "") }
        // Notation: ISO, ND, `12s`, `1d`, `2x`, `M =` and the `Dev -10%` the legend explains.
        rest = rest.replace(Regex("ISO|ND|Dev(?= -10%)|(?<=\\d)[sdx]\\b|\\b[A-Z](?= =)"), "")
        return text.takeIf { Regex("[A-Za-z]").containsMatchIn(rest) }
    }

    /** The core's own English for everything the surface shows. */
    private fun ReciprocityDetailsDisplayState.coreText(): List<String> =
        listOfNotNull(title, subtitle, statusText, statusDetailText, sourceText, calculationText, sourceNote) +
            modelOptions.map { it.label } + legendLines +
            (referenceRows + sourceReferenceRows + guidanceBoundaryRows).flatMap { row ->
                row.metered.unbrokenPieces.map { it.plainText } + row.value.plainText + listOfNotNull(row.belowNote)
            }

    @Test
    fun noPresetFilmLeavesEnglishInKoreanOrChangesEnglish() {
        val cases = presetCases()
        var case by mutableStateOf(cases.first())
        rule.setContent {
            Localized {
                key(case, language) { ReciprocityDetailsScreen(case.state, onBack = {}, onSelectModel = {}) }
            }
        }
        val english = sortedSetOf<String>()
        val changed = sortedSetOf<String>()
        for (next in cases) {
            rule.runOnIdle { case = next; language = "ko" }
            textNodes().mapNotNullTo(english) { next.englishLeftIn(it.text()) }
            rule.runOnIdle { language = "en" }
            val shown = textNodes().map { it.text() }.toSet()
            next.state.coreText().filterTo(changed) { it !in shown }
        }
        assertTrue("left in English:\n${english.joinToString("\n")}", english.isEmpty())
        assertTrue("changed in English:\n${changed.joinToString("\n")}", changed.isEmpty())
    }

    /** Words no preset film shows now, beside text that must pass through. */
    @Test
    fun coreWordsHaveKoreanAndUnknownTextPassesThrough() {
        val shorter = "현재 입력이 이 표의 출처 범위를 초과합니다. 보정 값은 마지막 "
        val korean = linkedMapOf(
            "Development adjustment -10%" to "현상 조정 -10%",
            "Color correction CC10R" to "색 보정 CC10R",
            "+0.33 stops · " to "+0.33 스톱 · ",
            "+1 stop" to "+1 스톱",
            "-1.5 stops" to "-1.5 스톱",
            "Color correction: CC10R = color-compensating red filtration." to "색 보정: CC10R = 빨강 보정 필터",
            "Color correction: B = blue filtration." to "색 보정: B = 파랑 보정 필터",
            "Color correction: Y = yellow filtration." to "색 보정: Y = 노랑 보정 필터",
            "Color correction: C = cyan filtration." to "색 보정: C = 시안 보정 필터",
            "Color correction: X = color filtration." to "색 보정: X = 색 보정 필터",
            "Source data through" to "출처 데이터 범위",
            "Table lookup" to "표 조회",
            "Manufacturer graph" to "제조사 그래프",
            "Community guidance" to "커뮤니티 가이드",
            "User-supplied" to "사용자 제공",
            "Unknown" to "알 수 없음",
            "Archival no correction" to "이전 자료 보정 없음",
            "Archival limited guidance" to "이전 자료 제한 가이드",
            "Archival formula" to "이전 자료 공식",
            "Archival table" to "이전 자료 표",
            "Secondary no correction" to "2차 출처 보정 없음",
            "Secondary limited guidance" to "2차 출처 제한 가이드",
            "Secondary formula" to "2차 출처 공식",
            "Secondary table" to "2차 출처 표",
            "Custom no correction" to "커스텀 보정 없음",
            "Custom limited guidance" to "커스텀 제한 가이드",
            "Custom formula" to "커스텀 공식",
            "Custom table" to "커스텀 표",
            "Current input is beyond this table's source range. " +
                "The corrected value is extrapolated past the last table anchor." to "${shorter}표 앵커를 넘어 외삽된 값입니다.",
            "Current input is beyond this table's source range. " +
                "The corrected value is extrapolated past the last community table anchor." to
                "${shorter}커뮤니티 표 앵커를 넘어 외삽된 값입니다.",
            "Manufacturer guidance: 64 sec is not recommended. " +
                "Current input is outside the supported range and no quantified corrected point is available." to
                "제조사 가이드: 64 sec is not recommended. 현재 입력이 지원 범위를 벗어나며 정량 보정 지점이 없습니다.",
            "Add at least two anchors to fit a formula." to "공식을 피팅하려면 앵커를 2개 이상 추가하세요.",
            "Anchor times must be positive to fit a formula." to "공식을 피팅하려면 앵커 시간이 양수여야 합니다.",
            "Anchors must span more than one metered time." to "앵커는 서로 다른 측정 시간을 두 개 이상 포함해야 합니다.",
            "These anchors do not produce a usable formula." to "이 앵커로는 사용 가능한 공식을 만들 수 없습니다.",
        )
        val unknown = listOf(
            "Velvia 50", "2x · ", "<= ", "", "Color correction", "Stops at 3 stops", "-10% development",
            "Manufacturer guidance: 64 sec is not recommended.",
            "Effective exposure 1 to 2 sec per published data sheet (range preserved as note).",
        )
        val english = korean.keys + unknown
        var shown = emptyMap<String, String>()
        rule.setContent { Localized { shown = english.associateWith { localizedCoreText(it) } } }
        rule.runOnIdle {
            assertEquals((korean + unknown.associateWith { it }).entries.joinToString("\n"), shown.entries.joinToString("\n"))
            language = "en"
        }
        rule.runOnIdle { assertEquals(english.toList(), shown.values.toList()) }
    }

    /**
     * A 360dp phone, with a two-digit error beside times over an hour. An error
     * stays on one line, uncut, also at the editor's largest text.
     */
    @Test
    fun theFittedFormulaAndItsStopErrorsAreWholeInKorean() {
        val errors = listOf(-12.34, 0.25)
        val formula = CustomTableFittedFormula.FittedFormula(
            coefficientSeconds = 1.2, exponent = 1.1, offsetSeconds = 0.0, referenceMeteredTimeSeconds = 1.0,
            noCorrectionThroughSeconds = 0.5, sourceRangeThroughSeconds = 86_399.0,
            comparisonRows = errors.map { CustomTableFittedFormula.ComparisonRow(35_999.0, 86_399.0, 86_399.0, 1.0, it) },
            worstAbsoluteStopError = 12.34, quality = CustomTableFittedFormula.FitQuality.poor, anchorCount = 3,
        )
        var fontScale by mutableStateOf(1f)
        rule.setContent {
            Localized {
                CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                    Column(Modifier.width(328.dp)) {
                        ReferencePointsSection(errors.map { CustomFilmReferencePointRow(35_999.0, 86_399.0, 86_399.0, it) })
                        FittedFormulaSection(CustomTableFittedFormula.Outcome.Available(formula), onCreateFormula = {})
                    }
                }
            }
        }
        assertEquals(1, textNodes().count { it.text() == "낮은 피팅 · 최대 오차 12.34 스톱" })
        for (scale in listOf(1f, MaxCappedFontScale)) {
            rule.runOnIdle { fontScale = scale }
            val cells = textNodes().filter { Regex("[+-]\\d+\\.\\d\\d 스톱").matches(it.text()) }
            assertEquals(listOf("-12.34 스톱", "+0.25 스톱", "-12.34 스톱", "+0.25 스톱"), cells.map { it.text() })
            for (cell in cells) {
                val layout = mutableListOf<TextLayoutResult>()
                    .also { cell.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(it) }.single()
                val width = ceil(layout.multiParagraph.maxIntrinsicWidth)
                val message = "${cell.text()} at $scale: $width of ${layout.size.width}px"
                assertEquals(message, 1, layout.lineCount)
                assertTrue(message, width <= layout.size.width)
            }
        }

        rule.runOnIdle { language = "en" }
        val english = textNodes().map { it.text() }
        assertEquals(2, english.count { it == "-12.34 st" })
        assertEquals(1, english.count { it == "Poor fit · worst 12.34 st" })
    }
}
