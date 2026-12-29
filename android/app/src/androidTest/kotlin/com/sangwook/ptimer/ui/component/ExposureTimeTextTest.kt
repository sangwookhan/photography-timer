// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.ui.component

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.sangwook.ptimer.core.exposure.ExposureTimeNotation
import com.sangwook.ptimer.core.exposure.ExposureTimePhrase
import com.sangwook.ptimer.ui.theme.PTimerTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import kotlin.math.ceil

/** The parenthesized seconds move whole; nothing is cut or split (EXPOSURE-067). */
class ExposureTimeTextTest {
    @get:Rule val rule = createComposeRule()

    private val time = ExposureTimeNotation.of(200.0)

    private fun layoutOf(text: String): Pair<Rect, TextLayoutResult> {
        val node = rule.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode()
        val layouts = mutableListOf<TextLayoutResult>()
        node.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
        return node.boundsInRoot to layouts.single()
    }

    private fun wholeBounds(text: String): Rect {
        val (bounds, layout) = layoutOf(text)
        // `hasVisualOverflow` compares with the room offered, not with the text.
        assertTrue("$text is cut", ceil(layout.multiParagraph.maxIntrinsicWidth) <= layout.size.width)
        assertFalse("$text is cut", layout.didOverflowHeight)
        assertEquals(text, 1, layout.lineCount)
        return bounds
    }

    @Test fun secondsFollowTheValueAndMoveBelowWholeWhenNarrow() {
        val width = mutableStateOf(300.dp)
        rule.setContent {
            PTimerTheme {
                // An intrinsic parent must be able to measure the component.
                Row(Modifier.width(width.value).height(IntrinsicSize.Min)) {
                    ExposureTimeText(
                        time,
                        primaryStyle = MaterialTheme.typography.headlineSmall,
                        secondsStyle = MaterialTheme.typography.labelMedium,
                    )
                }
            }
        }
        val wideValue = wholeBounds("03:20")
        val wideSeconds = wholeBounds("(200s)")
        assertTrue(wideSeconds.left >= wideValue.right)
        assertTrue("one line", wideSeconds.top < wideValue.bottom)
        assertTrue("smaller", wideSeconds.height < wideValue.height)
        // One line shares a baseline.
        val (_, valueLayout) = layoutOf("03:20")
        val (_, secondsLayout) = layoutOf("(200s)")
        assertEquals(wideValue.top + valueLayout.firstBaseline, wideSeconds.top + secondsLayout.firstBaseline, 1f)
        // Assistive technology reads one item.
        val merged = rule.onNodeWithText("03:20").fetchSemanticsNode().config[SemanticsProperties.Text].map { it.text }
        assertEquals(listOf("03:20", "(200s)"), merged)

        rule.runOnIdle { width.value = 80.dp }
        rule.waitForIdle()
        val narrowValue = wholeBounds("03:20")
        val narrowSeconds = wholeBounds("(200s)")
        assertTrue(narrowSeconds.top >= narrowValue.bottom)
        assertEquals(narrowValue.left, narrowSeconds.left, 1f)
    }

    @Test fun reservedRoomKeepsTheValueInPlace() {
        val shown = mutableStateOf(ExposureTimeNotation.of(2.0))
        val width = mutableStateOf(300.dp)
        val reserved: Dp = 70.dp
        rule.setContent {
            PTimerTheme {
                Box(Modifier.width(width.value)) {
                    ExposureTimeText(
                        shown.value,
                        primaryStyle = MaterialTheme.typography.headlineSmall,
                        secondsStyle = MaterialTheme.typography.labelMedium,
                        modifier = Modifier.width(width.value),
                        horizontalAlignment = Alignment.End,
                        reservedSecondsWidth = reserved,
                    )
                }
            }
        }
        val without = wholeBounds("2s").right
        rule.runOnIdle { shown.value = time }
        rule.waitForIdle()
        assertEquals(without, wholeBounds("03:20").right, 1f)

        // Too narrow to keep the room: the value uses the whole width.
        rule.runOnIdle { shown.value = ExposureTimeNotation.of(2.0); width.value = 80.dp }
        rule.waitForIdle()
        assertEquals(with(rule.density) { 80.dp.toPx() }, wholeBounds("2s").right, 1f)
    }

    @Test fun sentenceWrapsWithoutSplittingTheSeconds() {
        val phrase = ExposureTimePhrase(
            ExposureTimePhrase.Part.Words("<= "),
            ExposureTimePhrase.Part.Time(ExposureTimeNotation.of(0.5)),
        )
        val width = mutableStateOf(300.dp)
        rule.setContent {
            PTimerTheme {
                Box(Modifier.width(width.value)) {
                    ExposureTimeSentence(phrase, style = MaterialTheme.typography.bodyMedium, localizedWords = { it })
                }
            }
        }
        val text = "<= 1/2 (0.500s)"
        assertEquals(1, layoutOf(text).second.lineCount)

        rule.runOnIdle { width.value = 60.dp }
        rule.waitForIdle()
        val narrow = layoutOf(text).second
        assertFalse(narrow.didOverflowHeight)
        assertEquals(2, narrow.lineCount)
        assertEquals(text.indexOf("("), narrow.getLineStart(1))
    }
}
