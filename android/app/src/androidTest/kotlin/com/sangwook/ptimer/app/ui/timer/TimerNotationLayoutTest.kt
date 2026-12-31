// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.timer

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import com.sangwook.ptimer.app.vm.ShootingUiState
import com.sangwook.ptimer.app.vm.TimerCardState
import com.sangwook.ptimer.core.timer.TimerIdentity
import com.sangwook.ptimer.core.timer.TimerStatus
import com.sangwook.ptimer.ui.theme.PTimerTheme
import java.time.Instant
import java.util.UUID
import kotlin.math.ceil
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The exposure notation on the timer cards: whole, and in the same room as before. */
class TimerNotationLayoutTest {
    @get:Rule val rule = createComposeRule()

    private fun state(
        seconds: Double,
        subtitle: String,
        left: Double = 7.0,
        status: TimerStatus = TimerStatus.paused,
    ) = ShootingUiState(
        active = listOf(
            TimerCardState(
                id = UUID.randomUUID(),
                order = 1,
                identity = TimerIdentity(title = "Camera 1", subtitle = subtitle, filmName = "No film"),
                status = status,
                remainingSeconds = left,
                endDate = Instant.EPOCH,
                remainingAtCancelSeconds = left.takeIf { status == TimerStatus.canceled },
                durationSeconds = seconds,
            ),
        ),
        now = Instant.EPOCH,
    )

    private fun boundsOf(text: String): Rect =
        rule.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot

    private fun layoutOf(text: String): TextLayoutResult {
        val layouts = mutableListOf<TextLayoutResult>()
        rule.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode()
            .config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
        return layouts.single()
    }

    private fun wholeBounds(text: String): Rect {
        val layout = layoutOf(text)
        assertTrue("$text is cut", ceil(layout.multiParagraph.maxIntrinsicWidth) <= layout.size.width)
        assertEquals(text, 1, layout.lineCount)
        return boundsOf(text)
    }

    @Test fun exposureLineKeepsTheCardsSize() {
        // Text with no known source is drawn as one plain line, like every
        // second line was before.
        val shown = mutableStateOf(state(200.0, "Stored text"))
        val width = mutableStateOf(360.dp)
        rule.setContent {
            PTimerTheme {
                Box(Modifier.width(width.value)) {
                    FullTimerList(state = shown.value, onEvent = {}, onCollapse = {}, focusId = null)
                }
            }
        }
        fun room() = boundsOf("7s").top - boundsOf("Camera 1").bottom
        val before = room()

        rule.runOnIdle { shown.value = state(43_200.0, "Corrected Exposure 12:00:00") }
        rule.waitForIdle()
        assertEquals(before, room(), 1f)
        val name = wholeBounds("Reciprocity")
        val value = wholeBounds("12:00:00")
        val seconds = wholeBounds("(43200s)")
        assertTrue(value.left > name.right && seconds.left > value.right)
        assertTrue(seconds.top < value.bottom)

        // A long name gives way; the time does not.
        rule.runOnIdle { shown.value = state(43_200.0, "Adjusted Exposure 12:00:00"); width.value = 230.dp }
        rule.waitForIdle()
        assertEquals(before, room(), 1f)
        assertTrue(wholeBounds("(43200s)").top < wholeBounds("12:00:00").bottom)
    }

    @Test fun miniCardShowsItsWholeTotal() {
        val shown = mutableStateOf(state(1.0, ""))
        rule.setContent { PTimerTheme { MiniTimerBar(state = shown.value, onOpen = {}) } }
        for ((seconds, text) in listOf(
            0.0687 to "1/15",
            200.0 to "03:20",
            86_399.0 to "23:59:59",
            359 * 86_400.0 to "≈11mo 29d",
        )) {
            rule.runOnIdle { shown.value = state(seconds, "Target Exposure x") }
            rule.waitForIdle()
            wholeBounds(text)
        }
    }

    @Test fun miniCardShowsItsWholeTimeLeft() {
        val shown = mutableStateOf(state(1.0, ""))
        val isPhoneStrip = mutableStateOf(false)
        rule.setContent {
            PTimerTheme { MiniTimerBar(state = shown.value, onOpen = {}, readablePhoneText = isPhoneStrip.value) }
        }
        fun show(duration: Double, left: Double, status: TimerStatus = TimerStatus.paused) {
            rule.runOnIdle { shown.value = state(duration, "", left = left, status = status) }
            rule.waitForIdle()
        }
        val day = 86_400.0
        for (phoneStrip in listOf(false, true)) {
            rule.runOnIdle { isPhoneStrip.value = phoneStrip }
            for ((duration, left, text) in listOf(
                Triple(9_600.0, 9_544.557, "02:39:04"),
                Triple(day, day - 0.1, "23:59:59"),
                Triple(400 * day, 359 * day, "11mo 29d"),
            )) {
                show(duration, left)
                wholeBounds(text)
            }
        }

        // The phone strip's card keeps its width while a one-day timer runs and ends.
        fun cardWidth() = rule.onNode(hasClickAction()).fetchSemanticsNode().boundsInRoot.width
        // The total reads "1d" too, so the time left is not looked up by its text here.
        show(day, day)
        val full = cardWidth()
        show(day, day - 0.1)
        assertEquals(full, cardWidth(), 0f)
        show(day, day - 0.1, TimerStatus.canceled)
        assertEquals(full, cardWidth(), 0f)

        // Under an hour, a canceled card is only as wide as its own word needs.
        show(200.0, 100.0, TimerStatus.canceled)
        val word = ceil(layoutOf("Canceled").multiParagraph.maxIntrinsicWidth)
        with(rule.density) { assertTrue(cardWidth() <= maxOf(96.dp.toPx(), word + 22.dp.toPx()) + 1f) }
    }

    @Test fun canceledRecordUsesCompactTimeLeft() {
        val shown = state(9_600.0, "", left = 9_544.557, status = TimerStatus.canceled)
        rule.setContent {
            PTimerTheme { FullTimerList(state = shown, onEvent = {}, onCollapse = {}, focusId = null) }
        }
        rule.onNodeWithText("02:39:04", substring = true, useUnmergedTree = true).assertExists()
        rule.onNodeWithText("02:39:04.", substring = true, useUnmergedTree = true).assertDoesNotExist()
    }
}
