// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.sangwook.ptimer.app.ui.MaxCappedFontScale
import com.sangwook.ptimer.core.customfilm.CustomFilmCheckpointRow
import com.sangwook.ptimer.core.customfilm.CustomFilmReferencePointRow
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.exposure.ExposureTimePhrase
import com.sangwook.ptimer.ui.theme.PTimerTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import kotlin.math.ceil

/** The editor's times stay whole on a 360dp phone at the editor's largest text (EXPOSURE-067). */
class CustomFilmEditorTimeLayoutTest {
    @get:Rule val rule = createComposeRule()

    private fun textNodes(): List<SemanticsNode> =
        rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsActions.GetTextLayoutResult), useUnmergedTree = true)
            .fetchSemanticsNodes()

    private fun SemanticsNode.text() = config[SemanticsProperties.Text].single().text

    private fun SemanticsNode.layout(): TextLayoutResult = mutableListOf<TextLayoutResult>()
        .also { config[SemanticsActions.GetTextLayoutResult].action!!.invoke(it) }.single()

    private fun assertWhole(node: SemanticsNode) {
        val layout = node.layout()
        assertEquals(node.text(), 1, layout.lineCount)
        assertTrue("${node.text()} is cut", ceil(layout.multiParagraph.maxIntrinsicWidth) <= layout.size.width)
    }

    @Test fun tableTimesAreWholeAndKeepTheirColumns() {
        // The longest values the notation gives, beside short ones.
        val times = listOf(0.5, 2_000.0, 35_999.0, 86_399.0)
        rule.setContent {
            PTimerTheme {
                CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, MaxCappedFontScale)) {
                    Column(Modifier.width(328.dp).verticalScroll(rememberScrollState())) {
                        ReferencePointsSection(times.map { CustomFilmReferencePointRow(it, it, it, 0.12) })
                        CheckpointTable(times.map { CustomFilmCheckpointRow(it, it, 0.7, false) })
                    }
                }
            }
        }
        val nodes = textNodes()
        for (time in times.map { ExposureTimeNotation.of(it) }) {
            val primary = nodes.filter { it.text() == time.primaryText }
            val seconds = nodes.filter { it.text() == time.secondsText }
            assertEquals(time.primaryText, 5, primary.size)
            assertEquals(time.secondsText, 5, seconds.size)
            (primary + seconds).forEach(::assertWhole)
            // Within a row the values share one line and never touch.
            for (row in listOf(primary.take(3), primary.drop(3))) {
                row.zipWithNext { left, right ->
                    assertEquals(left.boundsInRoot.top, right.boundsInRoot.top, 1f)
                    assertTrue(left.boundsInRoot.right < right.boundsInRoot.left)
                }
            }
        }
    }

    @Test fun summaryRowsKeepTheLabelAndTheSecondsWhole() {
        val sourceRange = ExposureTimePhrase.inSentence("Through %1\$s · last anchor", ExposureTimeNotation.of(35_999.0))
        val automatic = ExposureTimePhrase.inSentence("%1\$s · auto", ExposureTimeNotation.of(0.5))
        rule.setContent {
            PTimerTheme {
                CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, MaxCappedFontScale)) {
                    // The form card's room on a 360dp phone.
                    Column(Modifier.width(304.dp)) {
                        EditorTimeRow("No correction", automatic, onClick = {})
                        EditorTimeRow("Source limit", durationPhrase("35999"), onClick = {})
                        EditorTimeRow("Source data", sourceRange)
                    }
                }
            }
        }
        val nodes = textNodes()
        for (text in listOf("No correction", "Source limit", "Source data", "09:59:59", "(35999s)")) {
            assertWhole(nodes.single { it.text() == text })
        }
        for (piece in listOf(sourceRange, automatic).flatMap { it.splitBeforeNote() }) {
            val layout = nodes.single { it.text() == piece.plainText }.layout()
            assertTrue(!layout.didOverflowHeight && !layout.didOverflowWidth)
            val seconds = piece.parts.firstNotNullOfOrNull { it as? ExposureTimePhrase.Part.Time }?.notation?.secondsText
            if (seconds == null) {
                assertEquals("the note is split", 1, layout.lineCount)
            } else {
                val start = piece.plainText.indexOf(seconds)
                assertEquals(layout.getLineForOffset(start), layout.getLineForOffset(start + seconds.length - 1))
            }
        }
    }

    private class Equation(
        val phone: Int,
        val fontScale: Float,
        val tc0: String,
        val tm0: String,
        val exponent: String,
        val offset: String,
        val oneLine: Boolean,
    ) {
        val tokens = listOf("=", "${tc0}s", "×", "(", "Tm", "${tm0}s", ")", exponent, "+", "${offset}s")
        val name = "${phone}dp x$fontScale ${tokens.joinToString(" ")}"
    }

    /** Every value and sign of the equation is on screen without a sideways swipe. */
    @Test fun formulaShowsEveryValueInsideItsCard() {
        val equations = listOf(
            Equation(360, 1f, "1", "1", "1.3", "0", oneLine = true),
            Equation(360, 1f, "1.2099", "1", "1.1724", "0", oneLine = false),
            Equation(360, MaxCappedFontScale, "1", "1", "1.3", "0", oneLine = false),
            Equation(360, MaxCappedFontScale, "1234.5678", "1000", "1.1724", "200", oneLine = false),
            Equation(411, 1f, "1", "1", "1.3", "0", oneLine = true),
            Equation(411, 1f, "1.2099", "1", "1.1724", "0", oneLine = true),
        )
        var shown by mutableStateOf(equations.first())
        var tapped: EditField? = null
        rule.setContent {
            PTimerTheme {
                CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, shown.fontScale)) {
                    // The editor keeps 16dp on each side of its cards.
                    Column(Modifier.width((shown.phone - 32).dp)) {
                        FormCard {
                            FormulaEquation(
                                shown.tc0, shown.tm0, shown.exponent, shown.offset,
                                editing = null, onToggle = { tapped = it },
                            )
                        }
                    }
                }
            }
        }
        val failures = equations.mapNotNull { equation ->
            shown = equation
            rule.waitForIdle()
            runCatching { assertEquation(equation) { tapped.also { tapped = null } } }
                .exceptionOrNull()?.let { "${equation.name}: ${it.message}" }
        }
        assertTrue(failures.joinToString("\n"), failures.isEmpty())
    }

    private fun assertEquation(equation: Equation, takeTapped: () -> EditField?) {
        val nodes = textNodes()
        assertEquals(equation.tokens, nodes.map { it.text() })
        val chips = rule.onAllNodes(hasClickAction()).fetchSemanticsNodes()
        assertEquals(4, chips.size)
        val content = with(rule.density) { 12.dp.toPx()..(equation.phone - 32 - 12).dp.toPx() }
        // The text, and the chips' own outlines.
        for (node in nodes + chips) {
            val left = node.positionInRoot.x
            assertTrue(
                "${node.config[SemanticsProperties.Text].single().text} spans $left..${left + node.size.width}, card $content",
                left >= content.start && left + node.size.width <= content.endInclusive,
            )
        }
        nodes.forEach(::assertWhole)

        // A new line starts only at × or +. Tm shares its place with the value under it.
        nodes.filter { it.text() != "Tm" }.zipWithNext { before, after ->
            if (after.positionInRoot.x <= before.positionInRoot.x) {
                assertTrue("line starts at ${after.text()}", after.text() in listOf("×", "+"))
            }
        }
        val signs = nodes.filter { it.text() in listOf("=", "×", "+") }.map { it.positionInRoot.y }
        assertEquals("on one line", equation.oneLine, signs.max() - signs.min() <= 1f)

        // Each chip answers over at least 48dp, and no chip takes another's touches.
        val target = with(rule.density) { 48.dp.toPx() }
        chips.zip(listOf(EditField.Tc0, EditField.Tm0, EditField.P, EditField.B)) { chip, field ->
            val visible = Rect(chip.positionInRoot, Offset(chip.positionInRoot.x + chip.size.width, chip.positionInRoot.y + chip.size.height))
            val x = maxOf(visible.width, target) / 2 - 2
            val y = maxOf(visible.height, target) / 2 - 2
            for (edge in listOf(Offset(-x, 0f), Offset(x, 0f), Offset(0f, -y), Offset(0f, y))) {
                rule.onRoot().performTouchInput { click(visible.center + edge) }
                rule.waitForIdle()
                assertEquals("touch at $edge of $field", field, takeTapped())
            }
        }
    }
}
