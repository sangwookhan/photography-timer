// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.notify

import com.sangwook.ptimer.app.vm.TimerCardState
import com.sangwook.ptimer.core.timer.TimerIdentity
import com.sangwook.ptimer.core.timer.TimerStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.util.UUID

/** The English strings as the app shows them. */
internal val EnglishAlertWords = TimerAlertWords(
    noFilm = "No film",
    sourceName = { it },
    ongoing = { clock, count ->
        if (count == 1) "Expected completion $clock" else "Expected completion $clock · $count timers"
    },
)

class TimerAlertPlannerTest {

    private fun plan(
        active: List<TimerCardState>,
        words: TimerAlertWords = EnglishAlertWords,
        formatClock: (Long) -> String,
    ) = TimerAlertPlanner.plan(active, words, formatClock)

    private fun card(
        status: TimerStatus,
        endMillis: Long,
        title: String = "T",
        subtitle: String = "",
        durationSeconds: Double = 0.0,
    ) = TimerCardState(
        id = UUID.randomUUID(),
        order = 1,
        identity = TimerIdentity(title = title, subtitle = subtitle, baseLine = "", slotLabel = ""),
        status = status,
        remainingSeconds = 10.0,
        endDate = Instant.ofEpochMilli(endMillis),
        remainingAtCancelSeconds = null,
        durationSeconds = durationSeconds,
    )

    @Test
    fun shortTimerSchedulesCompletionOnly() {
        val plan = plan(
            listOf(card(TimerStatus.running, endMillis = 25_000, durationSeconds = 25.0)),
        ) { "clock" }
        assertEquals(listOf(AlertStage.MAIN), plan.alarms.map { it.stage })
    }

    @Test
    fun mediumTimerSchedulesPre1FiveSecondsBeforeCompletion() {
        val plan = plan(
            listOf(card(TimerStatus.running, endMillis = 45_000, durationSeconds = 45.0)),
        ) { "clock" }

        val byStage = plan.alarms.associateBy { it.stage }
        assertEquals(setOf(AlertStage.PRE1, AlertStage.MAIN), byStage.keys)
        assertEquals(40_000L, byStage[AlertStage.PRE1]!!.triggerAtEpochMillis)
        assertEquals(5, byStage[AlertStage.PRE1]!!.secondsBeforeCompletion)
        assertEquals(45_000L, byStage[AlertStage.MAIN]!!.triggerAtEpochMillis)
    }

    @Test
    fun longTimerSchedulesPre1AtTenAndPre2AtFiveBeforeCompletion() {
        val plan = plan(
            listOf(card(TimerStatus.running, endMillis = 75_000, durationSeconds = 75.0)),
        ) { "clock" }

        val byStage = plan.alarms.associateBy { it.stage }
        assertEquals(setOf(AlertStage.PRE1, AlertStage.PRE2, AlertStage.MAIN), byStage.keys)
        assertEquals(65_000L, byStage[AlertStage.PRE1]!!.triggerAtEpochMillis)
        assertEquals(10, byStage[AlertStage.PRE1]!!.secondsBeforeCompletion)
        assertEquals(70_000L, byStage[AlertStage.PRE2]!!.triggerAtEpochMillis)
        assertEquals(5, byStage[AlertStage.PRE2]!!.secondsBeforeCompletion)
        assertEquals(75_000L, byStage[AlertStage.MAIN]!!.triggerAtEpochMillis)
    }

    @Test
    fun preAlertsDoNotAffectOngoingOrStageSequence() {
        val plan = plan(
            listOf(
                card(TimerStatus.running, endMillis = 90_000, title = "Camera 1", durationSeconds = 90.0),
                card(TimerStatus.running, endMillis = 50_000, title = "Camera 2", durationSeconds = 50.0),
            ),
        ) { millis -> "@$millis" }

        // Ongoing + stages still track completions only (the soonest end), even
        // though pre-alerts now pad plan.alarms.
        assertEquals("Camera 2", plan.ongoing!!.title)
        assertEquals(listOf(50_000L, 90_000L), plan.stages.map { it.endMillis })
        // Camera 1 (>60s) contributes pre1+pre2+main; Camera 2 (30-60s) pre1+main.
        assertEquals(5, plan.alarms.size)
    }

    @Test
    fun noRunningTimersProducesNoAlarmsAndNoOngoing() {
        val plan = plan(
            listOf(card(TimerStatus.paused, 5000), card(TimerStatus.completed, 1000)),
        ) { "clock" }
        assertTrue(plan.alarms.isEmpty())
        assertNull(plan.ongoing)
    }

    @Test
    fun runningTimersYieldAlarmsAndOngoingSummaryFromSoonest() {
        val plan = plan(
            listOf(
                card(TimerStatus.running, 9000, "Camera 1"),
                card(TimerStatus.running, 3000, "Camera 2"),
                card(TimerStatus.paused, 1000, "Camera 3"),
            ),
        ) { millis -> "@$millis" }

        assertEquals(2, plan.alarms.size)
        assertEquals(setOf(9000L, 3000L), plan.alarms.map { it.triggerAtEpochMillis }.toSet())
        // Ongoing reflects the soonest-ending running timer (the live-countdown
        // representative) and the running count, in the iOS wording.
        assertEquals("Camera 2", plan.ongoing!!.title)
        assertEquals(3000L, plan.ongoing!!.endAtEpochMillis)
        assertTrue(plan.ongoing!!.text.contains("Expected completion"))
        assertTrue(plan.ongoing!!.text.contains("@3000"))
        assertTrue(plan.ongoing!!.text.contains("2 timers"))
    }

    @Test
    fun stagesAdvanceThroughEachRepresentativeAsTimersComplete() {
        val plan = plan(
            listOf(
                card(TimerStatus.running, 9000, "Camera 1"),
                card(TimerStatus.running, 3000, "Camera 2"),
                card(TimerStatus.paused, 1000, "Camera 3"),
            ),
        ) { millis -> "@$millis" }

        // One stage per running timer, ordered by end. The first stage equals
        // the initial ongoing; later stages drop the completed timers.
        assertEquals(listOf(3000L, 9000L), plan.stages.map { it.endMillis })
        assertEquals(plan.ongoing, plan.stages.first().content)
        // While Camera 2 (3000) is representative: 2 timers, ends @3000.
        assertEquals("Camera 2", plan.stages[0].content.title)
        assertTrue(plan.stages[0].content.text.contains("2 timers"))
        // After it completes, Camera 1 (9000) is the lone representative.
        assertEquals("Camera 1", plan.stages[1].content.title)
        assertEquals(9000L, plan.stages[1].content.endAtEpochMillis)
        assertTrue(plan.stages[1].content.text.contains("Expected completion"))
        assertTrue(plan.stages[1].content.text.contains("@9000"))
        assertTrue(!plan.stages[1].content.text.contains("timers"))
    }

    @Test
    fun completionAlarmsCarryCameraIdentityAndSourceLine() {
        val plan = plan(
            listOf(
                card(TimerStatus.running, 9000, title = "Camera 1 · No film", subtitle = "Adjusted Exposure 9s", durationSeconds = 200.0),
                card(TimerStatus.running, 3000, title = "Camera 2 · Velvia 50", subtitle = "Stored by hand"),
            ),
        ) { millis -> "@$millis" }

        // Each completion alarm carries the camera/film title + the shooting
        // source line, so the completion notification distinguishes which timer
        // and source finished (adjusted vs target are not interchangeable). The
        // time comes from the duration; an unknown source keeps its stored text.
        val byTitle = plan.alarms.associateBy { it.title }
        assertEquals(2, byTitle.size)
        assertEquals("Adjusted Exposure 03:20 (200s)", byTitle["Camera 1 · No film"]!!.subtitle)
        assertEquals("Stored by hand", byTitle["Camera 2 · Velvia 50"]!!.subtitle)
    }

    /** L10N-010: every text a notification carries comes from the given words; stored English only passes through. */
    @Test
    fun notificationTextsUseTheGivenWords() {
        val korean = TimerAlertWords(
            noFilm = "필름 없음",
            sourceName = { "<$it>" },
            ongoing = { clock, count -> if (count == 1) "완료 예정 $clock" else "완료 예정 $clock · 타이머 ${count}개" },
        )
        fun running(endMillis: Long, title: String, subtitle: String) =
            card(TimerStatus.running, endMillis, title, subtitle, durationSeconds = 200.0)
        val withoutNd = running(500_000, "C5 · Alpha", "Adjusted Exposure 200s").let {
            it.copy(identity = it.identity.copy(filmName = "Alpha", ndStops = 0.0, filterSummary = emptyList()))
        }
        val noFilm = running(300_000, "C3 · No film", "Adjusted Exposure 200s").let {
            it.copy(identity = it.identity.copy(filmName = "No film"))
        }
        val plan = plan(
            listOf(
                running(600_000, "No film · Alpha", "Written by hand 12s"),
                withoutNd,
                running(400_000, "C4 · Alpha", "Target Exposure 200s"),
                noFilm,
                running(700_000, "C7 · No film", "Adjusted Exposure 200s"),
                running(200_000, "C2 · Alpha", "Corrected Exposure 200s"),
            ),
            korean,
        ) { millis -> "@$millis" }

        val expected = listOf(
            Triple(200_000L, "C2 · Alpha", "<Corrected Exposure> 03:20 (200s)"),
            Triple(300_000L, "C3 · 필름 없음", "<Calculated> 03:20 (200s)"),
            Triple(400_000L, "C4 · Alpha", "<Target Exposure> 03:20 (200s)"),
            Triple(500_000L, "C5 · Alpha", "<Exposure without ND> 03:20 (200s)"),
            Triple(600_000L, "No film · Alpha", "Written by hand 12s"),
            Triple(700_000L, "C7 · 필름 없음", "<Adjusted Exposure> 03:20 (200s)"),
        )
        // Pre-alerts carry the same title as the completion they announce.
        for (stage in AlertStage.entries) {
            val alarms = plan.alarms.filter { it.stage == stage }.sortedBy { it.triggerAtEpochMillis }
            assertEquals("$stage", expected.map { it.second to it.third }, alarms.map { it.title to it.subtitle })
        }
        assertEquals(
            expected.mapIndexed { i, (end, title, _) ->
                OngoingStage(end, OngoingContent(title, korean.ongoing("@$end", expected.size - i), end))
            },
            plan.stages,
        )
        assertEquals("완료 예정 @200000 · 타이머 6개", plan.ongoing?.text)
        assertEquals("완료 예정 @700000", plan.stages.last().content.text)
    }
}
