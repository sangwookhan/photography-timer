// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.timer

import com.sangwook.ptimer.app.notify.AlertStage
import com.sangwook.ptimer.app.notify.TimerAlarmPlayer
import com.sangwook.ptimer.app.notify.EnglishAlertWords
import com.sangwook.ptimer.app.notify.TimerAlertPlanner
import com.sangwook.ptimer.app.persistence.PersistenceWriter
import com.sangwook.ptimer.app.vm.ShootingViewModel
import com.sangwook.ptimer.app.vm.TimerCardState
import com.sangwook.ptimer.core.persistence.PersistentWorkspaceSnapshot
import com.sangwook.ptimer.core.persistence.WorkspacePersistenceStoring
import com.sangwook.ptimer.core.persistence.WorkspaceSnapshotCodec
import com.sangwook.ptimer.core.timer.TimerIdentity
import com.sangwook.ptimer.core.timer.TimerStatus
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The timer's exposure line on the cards and in notifications (EXPOSURE-065, 067, 069). */
class TimerExposureLineTest {
    private val t0: Instant = Instant.parse("2026-06-20T00:00:00Z")

    private fun card(seconds: Double, subtitle: String = "Adjusted Exposure stored") = TimerCardState(
        id = UUID.randomUUID(),
        order = 1,
        identity = TimerIdentity(title = "Camera 1 · No film", subtitle = subtitle),
        status = TimerStatus.running,
        remainingSeconds = seconds,
        endDate = t0,
        remainingAtCancelSeconds = null,
        durationSeconds = seconds,
    )

    @Test
    fun timerSurfacesUseOneNotation() {
        for ((seconds, full, short) in listOf(
            Triple(0.0687, "1/15 (0.069s)", "1/15"),
            Triple(200.0, "03:20 (200s)", "03:20"),
        )) {
            val card = card(seconds)
            assertEquals(full, card.exposureLine()?.notation?.fullText)
            assertEquals(short, card.totalTime()?.shortText)
        }
    }

    @Test
    fun completionTextUsesFullNotation() {
        val card = card(0.289, subtitle = "Corrected Exposure 0.289s").copy(durationSeconds = 0.289)
        // The in-app notifier shows this text; every scheduled stage carries the same.
        assertEquals("Corrected Exposure 1/3 (0.289s)", card.exposureText { it })
        val long = card(200.0, subtitle = "Target Exposure 03:20")
        assertEquals("Target Exposure 03:20 (200s)", long.exposureText { it })
        val alarms = TimerAlertPlanner.plan(listOf(card, long), EnglishAlertWords) { "clock" }.alarms
        assertEquals(
            listOf(card.exposureText { it }),
            alarms.filter { it.timerId == card.id }.map { it.subtitle },
        )
        assertEquals(
            AlertStage.entries.associateWith { long.exposureText { it } },
            alarms.filter { it.timerId == long.id }.associate { it.stage to it.subtitle },
        )
    }

    @Test
    fun timerSubtitleSourceExtractsCanonicalTokensOnly() {
        assertEquals("Adjusted Exposure", timerSubtitleSource("Adjusted Exposure 34.133s"))
        assertEquals("Corrected Exposure", timerSubtitleSource("Corrected Exposure 02:39:14.557"))
        assertEquals("Target Exposure", timerSubtitleSource("Target Exposure 1m"))
        assertEquals("Calculated", timerSubtitleSource("Calculated 30s"))
        assertNull(timerSubtitleSource("Adjusted Exposure"))
        assertNull(timerSubtitleSource("Legacy free-form subtitle"))
    }

    private class MemoryStore(var json: String) : WorkspacePersistenceStoring {
        override fun loadSnapshot() = WorkspaceSnapshotCodec.decode(json)
        override fun saveSnapshot(snapshot: PersistentWorkspaceSnapshot) { json = WorkspaceSnapshotCodec.encode(snapshot) }
        override fun clearSnapshot() = Unit
    }

    private object SilentAlarm : TimerAlarmPlayer {
        override val soundingTimerId = MutableStateFlow<UUID?>(null)
        override fun playAlarm(timerId: UUID) = Unit
        override fun stop() = Unit
    }

    /** EXPOSURE-069: showing the new notation never rewrites an earlier record. */
    @Test
    fun earlierSavedTimersKeepTextAndShowNewNotation() {
        fun entry(order: Int, subtitle: String, duration: Double) =
            """{"snapshot":{"id":"00000000-0000-0000-0000-00000000000$order","status":"paused","duration":$duration,""" +
                """"startDate":"2026-06-20T00:00:00Z","expectedCompletionAt":null,"pausedRemainingDuration":5.25,""" +
                """"pausedAt":"2026-06-20T00:00:01Z","completedAt":null},"identity":{"title":"Camera 1 · Alpha",""" +
                """"subtitle":"$subtitle","baseLine":"","slotLabel":"C1","ndStops":3.0,"baseShutterSeconds":0.033,""" +
                """"adjustedShutterSeconds":0.267,"basisIncludesAdjusted":true,"filmName":"Alpha"},"order":$order}"""
        val saved = listOf(
            entry(4, "Corrected Exposure 02:39:14.557", 9_554.557),
            entry(3, "Written by hand 12s", 12.0),
            entry(2, "Target Exposure 1m", 0.0),
            entry(1, "Target Exposure 1m", -1.0),
        ).joinToString(",", """{"timers":[""", """],"schemaVersion":1}""")
        val store = MemoryStore(saved)
        val viewModel = ShootingViewModel(
            store = store,
            scope = CoroutineScope(Dispatchers.Unconfined),
            clock = { t0.plusSeconds(60) },
            alarmPlayer = SilentAlarm,
            persistenceWriter = PersistenceWriter { it() },
        )
        viewModel.restore(viewModel.readPersistedSnapshot())

        // restore() has already written the workspace back.
        assertEquals(WorkspaceSnapshotCodec.decode(saved), WorkspaceSnapshotCodec.decode(store.json))
        val cards = viewModel.uiState.value.let { it.active + it.history }.associateBy { it.order }
        assertEquals("02:39:15 (9555s)", cards.getValue(4).exposureLine()?.notation?.fullText)
        assertEquals("Corrected Exposure 02:39:15 (9555s)", cards.getValue(4).exposureText { it })
        for ((order, text) in listOf(3 to "Written by hand 12s", 2 to "Target Exposure 1m", 1 to "Target Exposure 1m")) {
            assertNull("$order", cards.getValue(order).exposureLine())
            assertEquals(text, cards.getValue(order).exposureText { it })
        }
        assertNull(card(Double.NaN).exposureLine())
        assertEquals("Adjusted Exposure stored", card(Double.POSITIVE_INFINITY).exposureText { it })
    }
}
