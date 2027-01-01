// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.vm

import com.sangwook.ptimer.app.notify.TimerAlarmPlayer
import com.sangwook.ptimer.app.notify.EnglishAlertWords
import com.sangwook.ptimer.app.notify.TimerAlertPlanner
import com.sangwook.ptimer.core.persistence.PersistentWorkspaceSnapshot
import com.sangwook.ptimer.core.persistence.WorkspacePersistenceStoring
import com.sangwook.ptimer.core.persistence.WorkspaceSnapshotCodec
import com.sangwook.ptimer.app.persistence.PersistenceWriter
import com.sangwook.ptimer.core.timer.TimerIdentity
import com.sangwook.ptimer.core.timer.TimerStatus
import java.io.IOException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID
import kotlin.math.pow
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import org.junit.Assert.assertNotEquals

class ShootingViewModelTest {

    private val t0: Instant = Instant.parse("2026-06-20T00:00:00Z")

    private class FakeStore : WorkspacePersistenceStoring {
        var saved: PersistentWorkspaceSnapshot? = null
        var toLoad: PersistentWorkspaceSnapshot? = null
        override fun loadSnapshot() = toLoad
        override fun saveSnapshot(snapshot: PersistentWorkspaceSnapshot) { saved = snapshot }
        override fun clearSnapshot() { saved = null }
    }

    /** In-memory alarm player so the VM's alarm wiring is testable off-device. */
    private class FakeAlarmPlayer : TimerAlarmPlayer {
        private val _soundingTimerId = MutableStateFlow<UUID?>(null)
        override val soundingTimerId: StateFlow<UUID?> = _soundingTimerId.asStateFlow()
        var stopCount = 0
            private set

        override fun playAlarm(timerId: UUID) { _soundingTimerId.value = timerId }
        override fun stop() { stopCount++; _soundingTimerId.value = null }

        /** Set the sounding timer without needing a Context (no real playback). */
        fun simulateSounding(timerId: UUID) { _soundingTimerId.value = timerId }
    }

    /** A store whose reads and writes always fail, to test restore resilience. */
    private class ThrowingStore : WorkspacePersistenceStoring {
        override fun loadSnapshot(): PersistentWorkspaceSnapshot? = throw RuntimeException("read failed")
        override fun saveSnapshot(snapshot: PersistentWorkspaceSnapshot) = throw RuntimeException("write failed")
        override fun clearSnapshot() = throw RuntimeException("clear failed")
    }

    private fun vm(
        store: WorkspacePersistenceStoring,
        alarmPlayer: TimerAlarmPlayer = FakeAlarmPlayer(),
        scope: CoroutineScope = CoroutineScope(Dispatchers.Unconfined),
        persistenceWriter: PersistenceWriter = PersistenceWriter { it() },
        clock: () -> Instant,
    ): ShootingViewModel {
        var counter = 0
        return ShootingViewModel(
            store = store,
            scope = scope,
            clock = clock,
            idProvider = { UUID.fromString("00000000-0000-0000-0000-%012d".format(++counter)) },
            alarmPlayer = alarmPlayer,
            // A synchronous writer runs the store write inline: these tests cover
            // state transitions and that a save is issued, not async timing. The
            // writer's real deferral, ordering, and lifecycle behavior are
            // covered by PersistenceWriterTest.
            persistenceWriter = persistenceWriter,
        )
    }

    private val identity = TimerIdentity(title = "Camera 1 · No film", slotLabel = "C1")

    @Test
    fun startAddsRunningTimerToActiveAndPersists() {
        val store = FakeStore()
        val sut = vm(store) { t0 }
        sut.onEvent(ShootingIntent.StartTimer(100.0, identity))
        val state = sut.uiState.value
        assertEquals(1, state.active.size)
        assertEquals(TimerStatus.running, state.active.first().status)
        assertEquals(100.0, state.active.first().remainingSeconds, 1e-9)
        assertNotNull(store.saved)
        assertTrue(sut.hasRunningTimers)
    }

    @Test
    fun pauseResumeCancelFlow() {
        val store = FakeStore()
        var nowSeconds = 0.0
        val sut = vm(store) { t0.plusSeconds(nowSeconds.toLong()) }
        sut.onEvent(ShootingIntent.StartTimer(100.0, identity))
        val id = sut.uiState.value.active.first().id

        nowSeconds = 30.0
        sut.onEvent(ShootingIntent.Pause(id))
        assertEquals(TimerStatus.paused, sut.uiState.value.active.first().status)
        assertEquals(70.0, sut.uiState.value.active.first().remainingSeconds, 1e-6)

        nowSeconds = 1000.0
        sut.onEvent(ShootingIntent.Resume(id))
        assertEquals(TimerStatus.running, sut.uiState.value.active.first().status)
        // Resumed end recomputed from now → still ~70 s remaining.
        assertEquals(70.0, sut.uiState.value.active.first().remainingSeconds, 1e-6)

        sut.onEvent(ShootingIntent.Cancel(id))
        val history = sut.uiState.value.history
        assertEquals(1, history.size)
        assertEquals(TimerStatus.canceled, history.first().status)
        assertEquals(70.0, history.first().remainingAtCancelSeconds!!, 1e-6)
    }

    @Test
    fun tickAutoCompletesRunningTimer() {
        val store = FakeStore()
        var now = t0
        val sut = vm(store) { now }
        sut.onEvent(ShootingIntent.StartTimer(10.0, identity))
        now = t0.plusSeconds(11)
        sut.tick(now)
        assertEquals(0, sut.uiState.value.active.size)
        assertEquals(TimerStatus.completed, sut.uiState.value.history.first().status)
    }

    @Test
    fun cloneFromRunningKeepsSourceRunning() {
        val store = FakeStore()
        val sut = vm(store) { t0 }
        sut.onEvent(ShootingIntent.StartTimer(100.0, identity))
        val sourceId = sut.uiState.value.active.first().id

        sut.onEvent(ShootingIntent.Clone(sourceId))

        val state = sut.uiState.value
        // Source stays running; a fresh running clone is added (clone never cancels).
        assertEquals(2, state.active.size)
        assertTrue(state.active.all { it.status == TimerStatus.running })
        assertTrue(state.active.any { it.id == sourceId })
        assertEquals(0, state.history.size)
    }

    @Test
    fun cloneFromPausedKeepsSourcePaused() {
        val store = FakeStore()
        var nowSeconds = 0L
        val sut = vm(store) { t0.plusSeconds(nowSeconds) }
        sut.onEvent(ShootingIntent.StartTimer(100.0, identity))
        val sourceId = sut.uiState.value.active.first().id
        nowSeconds = 30L
        sut.onEvent(ShootingIntent.Pause(sourceId))

        sut.onEvent(ShootingIntent.Clone(sourceId))

        val state = sut.uiState.value
        assertEquals(2, state.active.size)
        assertEquals(TimerStatus.paused, state.active.first { it.id == sourceId }.status)
        assertEquals(1, state.active.count { it.status == TimerStatus.running })
        assertEquals(0, state.history.size)
    }

    @Test
    fun cloneFromCompletedKeepsSourceAndStartsRunningClone() {
        val store = FakeStore()
        var now = t0
        val sut = vm(store) { now }
        sut.onEvent(ShootingIntent.StartTimer(10.0, identity))
        now = t0.plusSeconds(11)
        sut.tick(now)
        val completedId = sut.uiState.value.history.first().id

        sut.onEvent(ShootingIntent.Clone(completedId))

        val state = sut.uiState.value
        assertEquals(1, state.active.size)
        assertEquals(TimerStatus.running, state.active.first().status)
        assertEquals(10.0, state.active.first().remainingSeconds, 1e-6)
        // Completed source preserved in history.
        assertEquals(1, state.history.size)
        assertEquals(completedId, state.history.first().id)
        assertEquals(TimerStatus.completed, state.history.first().status)
    }

    @Test
    fun cloneFromCanceledKeepsSourceCanceled() {
        val store = FakeStore()
        var nowSeconds = 0L
        val sut = vm(store) { t0.plusSeconds(nowSeconds) }
        sut.onEvent(ShootingIntent.StartTimer(50.0, identity))
        val id = sut.uiState.value.active.first().id
        nowSeconds = 10L
        sut.onEvent(ShootingIntent.Cancel(id))

        sut.onEvent(ShootingIntent.Clone(id))

        val state = sut.uiState.value
        assertEquals(1, state.active.size)
        assertEquals(TimerStatus.running, state.active.first().status)
        assertEquals(50.0, state.active.first().remainingSeconds, 1e-6)
        // Canceled source preserved in history.
        assertEquals(1, state.history.size)
        assertEquals(id, state.history.first().id)
        assertEquals(TimerStatus.canceled, state.history.first().status)
    }

    @Test
    fun clonePreservesShootingIdentity() {
        val store = FakeStore()
        val sut = vm(store) { t0 }
        val rich = TimerIdentity(
            title = "Camera 2 · Kodak Portra 400",
            subtitle = "Corrected Exposure",
            baseLine = "1/30 -> 2s",
            slotLabel = "C2",
        )
        sut.onEvent(ShootingIntent.StartTimer(45.0, rich))
        val sourceId = sut.uiState.value.active.first().id

        sut.onEvent(ShootingIntent.Clone(sourceId))

        val clone = sut.uiState.value.active.first { it.id != sourceId }
        assertEquals(rich, clone.identity)
    }

    @Test
    fun clearCompletedRemovesCompletedAndKeepsCanceled() {
        val store = FakeStore()
        var now = t0
        val sut = vm(store) { now }
        // First timer auto-completes.
        sut.onEvent(ShootingIntent.StartTimer(10.0, identity))
        now = t0.plusSeconds(11)
        sut.tick(now)
        assertEquals(TimerStatus.completed, sut.uiState.value.history.first().status)
        // Second timer the user cancels.
        sut.onEvent(ShootingIntent.StartTimer(100.0, identity))
        val canceledId = sut.uiState.value.active.first().id
        sut.onEvent(ShootingIntent.Cancel(canceledId))
        assertEquals(2, sut.uiState.value.history.size)

        sut.onEvent(ShootingIntent.ClearCompleted)

        // Completed removed; canceled preserved; not all history wiped.
        val history = sut.uiState.value.history
        assertEquals(1, history.size)
        assertEquals(canceledId, history.first().id)
        assertEquals(TimerStatus.canceled, history.first().status)
    }

    @Test
    fun removeDeletesFromHistory() {
        val store = FakeStore()
        var now = t0
        val sut = vm(store) { now }
        sut.onEvent(ShootingIntent.StartTimer(10.0, identity))
        now = t0.plusSeconds(11); sut.tick(now)
        val id = sut.uiState.value.history.first().id
        sut.onEvent(ShootingIntent.Remove(id))
        assertEquals(0, sut.uiState.value.history.size)
    }

    @Test
    fun restoreWithFailingStoreFallsBackToEmptyAndStaysUsable() {
        val sut = vm(ThrowingStore()) { t0 }

        sut.restore(sut.readPersistedSnapshot()) // read failure must not crash

        assertEquals(0, sut.uiState.value.active.size)
        assertEquals(0, sut.uiState.value.history.size)
        // A start that cannot be saved is refused and explained, not a crash.
        sut.onEvent(ShootingIntent.StartTimer(100.0, identity))
        assertEquals(0, sut.uiState.value.active.size)
        assertEquals(TimerSaveFailure(isStart = true, outOfSpace = false), sut.failureNotice.value)
    }

    // TIMER-SAVE: starts and changes take effect only once saved.

    private class UnreliableStore : WorkspacePersistenceStoring {
        var failure: Throwable? = null
        var attempts = 0
        var saved = ""
        override fun loadSnapshot() = WorkspaceSnapshotCodec.decode(saved)
        override fun saveSnapshot(snapshot: PersistentWorkspaceSnapshot) {
            attempts++
            failure?.let { throw it }
            saved = WorkspaceSnapshotCodec.encode(snapshot)
        }
        override fun clearSnapshot() {}
    }

    /** Holds every write until the test finishes it. */
    private class HeldWriter : PersistenceWriter {
        val waiting = ArrayDeque<() -> Unit>()
        override fun submit(write: () -> Unit) { waiting += write }
        fun finishNext() = waiting.removeFirst()()
    }

    private fun ShootingViewModel.start(duration: Double): UUID {
        onEvent(ShootingIntent.StartTimer(duration, identity))
        return uiState.value.active.first().id
    }

    private fun ShootingViewModel.card(id: UUID) = uiState.value.run { active + history }.single { it.id == id }

    private fun relaunched(store: WorkspacePersistenceStoring, clock: () -> Instant) =
        vm(store, clock = clock).also { it.restore(it.readPersistedSnapshot()) }

    /** What the system reports when storage is full. */
    private val outOfSpace = IOException("write failed: ENOSPC (No space left on device)")

    @Test
    fun failedChangesLeaveEverythingAsItWas() {
        val store = UnreliableStore()
        var now = t0
        val sut = vm(store) { now }
        val finished = sut.start(1.0)
        sut.start(1.0)
        now = t0.plusSeconds(2)
        sut.tick(now)
        val running = sut.start(100.0)
        val paused = sut.start(200.0)
        sut.onEvent(ShootingIntent.Pause(paused))
        now = t0.plusSeconds(10)
        sut.tick(now)

        val start = ShootingIntent.StartTimer(50.0, identity)
        val pause = ShootingIntent.Pause(running)
        val presses = listOf(
            start,
            ShootingIntent.Clone(running),
            pause,
            ShootingIntent.Resume(paused),
            ShootingIntent.Cancel(running),
            ShootingIntent.Remove(finished),
            ShootingIntent.ClearCompleted,
        )
        val savedBefore = store.saved
        var emissions = 0
        val observer = CoroutineScope(Dispatchers.Unconfined).launch { sut.uiState.collect { emissions++ } }
        emissions = 0
        fun assertRefused(intent: ShootingIntent, error: Throwable, isOutOfSpace: Boolean) {
            store.failure = error
            store.attempts = 0
            sut.onEvent(intent)
            val isStart = intent is ShootingIntent.StartTimer || intent is ShootingIntent.Clone
            assertEquals("$intent", TimerSaveFailure(isStart, isOutOfSpace), sut.failureNotice.value)
            assertEquals("$intent", 0, emissions)
            assertEquals("$intent", 1, store.attempts)
            assertEquals(savedBefore, store.saved)
            sut.dismissFailureNotice()
        }
        presses.forEach { assertRefused(it, IOException("open failed: EACCES (Permission denied)"), false) }
        listOf(start, pause).forEach { assertRefused(it, outOfSpace, true) }

        // Nothing is retried by itself; pressing again works and survives a relaunch.
        store.failure = null
        store.attempts = 0
        sut.tick(now)
        assertEquals(0, store.attempts)
        for (intent in presses) {
            val before = sut.uiState.value
            sut.onEvent(intent)
            assertNotEquals("$intent", before, sut.uiState.value)
            assertNull("$intent", sut.failureNotice.value)
            assertEquals("$intent", sut.uiState.value, relaunched(store) { now }.uiState.value)
        }
        observer.cancel()
    }

    @Test
    fun changesPressedWhileSavingApplyInOrder() {
        val store = UnreliableStore()
        val writer = HeldWriter()
        var now = t0
        val sut = vm(store, persistenceWriter = writer) { now }
        fun press(second: Long, intent: ShootingIntent) {
            now = t0.plusSeconds(second)
            sut.onEvent(intent)
        }
        press(0, ShootingIntent.StartTimer(100.0, identity))
        writer.finishNext()
        press(0, ShootingIntent.StartTimer(200.0, identity))
        writer.finishNext()
        val (b, a) = sut.uiState.value.active.map { it.id }
        press(10, ShootingIntent.Pause(a))
        writer.finishNext()

        // a, 90 s left: resumed at 20, resumed again at 21, paused at 25.
        val before = sut.uiState.value
        press(20, ShootingIntent.Resume(a))
        press(21, ShootingIntent.Resume(a))
        press(25, ShootingIntent.Pause(a))
        assertEquals(before, sut.uiState.value)
        assertEquals(1, writer.waiting.size)
        now = t0.plusSeconds(40)
        writer.finishNext()
        assertEquals(TimerStatus.running, sut.card(a).status)
        assertEquals(t0.plusSeconds(110), sut.card(a).endDate)
        writer.finishNext()
        assertEquals(TimerStatus.paused, sut.card(a).status)
        assertEquals(85.0, sut.card(a).remainingSeconds, 1e-6)
        assertEquals(0, writer.waiting.size)
        press(41, ShootingIntent.Resume(a))
        writer.finishNext()

        // A refused change is not carried into the one waiting behind it.
        press(50, ShootingIntent.Pause(a))
        press(51, ShootingIntent.Pause(b))
        store.failure = IOException("write failed")
        writer.finishNext()
        store.failure = null
        writer.finishNext()
        for (shown in listOf(sut, relaunched(store) { now })) {
            assertEquals(TimerStatus.running, shown.card(a).status)
            assertEquals(TimerStatus.paused, shown.card(b).status)
            assertEquals(149.0, shown.card(b).remainingSeconds, 1e-6)
        }
        assertEquals(TimerSaveFailure(isStart = false, outOfSpace = false), sut.failureNotice.value)

        // A pause waiting behind a cancel leaves the timer canceled.
        press(60, ShootingIntent.Cancel(a))
        press(61, ShootingIntent.Pause(a))
        while (writer.waiting.isNotEmpty()) writer.finishNext()
        assertEquals(TimerStatus.canceled, sut.card(a).status)
    }

    @Test
    fun completionWaitsForTheSaveInProgress() {
        val writer = HeldWriter()
        var now = t0
        val sut = vm(UnreliableStore(), persistenceWriter = writer) { now }
        repeat(2) {
            sut.onEvent(ShootingIntent.StartTimer(10.0, identity))
            writer.finishNext()
        }
        val (other, pausing) = sut.uiState.value.active.map { it.id }
        now = t0.plusSeconds(9)
        sut.onEvent(ShootingIntent.Pause(pausing))
        now = t0.plusSeconds(12)
        sut.tick(now)
        assertEquals(2, sut.uiState.value.active.size)
        assertEquals(1, writer.waiting.size)

        writer.finishNext()
        sut.tick(now)
        assertEquals(TimerStatus.paused, sut.card(pausing).status)
        assertEquals(1.0, sut.card(pausing).remainingSeconds, 1e-6)
        assertEquals(TimerStatus.completed, sut.card(other).status)
        assertEquals(t0.plusSeconds(10), sut.card(other).endDate)
    }

    @Test
    fun saveInProgressOutlivesItsScope() {
        val store = UnreliableStore()
        val writer = HeldWriter()
        val scope = CoroutineScope(Dispatchers.Unconfined)
        val sut = vm(store, scope = scope, persistenceWriter = writer) { t0 }
        sut.onEvent(ShootingIntent.StartTimer(100.0, identity))
        scope.cancel()
        writer.finishNext()
        assertEquals(100.0, relaunched(store) { t0 }.uiState.value.active.single().remainingSeconds, 1e-6)
    }

    @Test
    fun completionDoesNotDependOnSaving() {
        val store = UnreliableStore()
        var now = t0
        val sut = vm(store) { now }
        val first = sut.start(10.0)
        val second = sut.start(20.0)
        store.failure = outOfSpace

        now = t0.plusSeconds(11)
        sut.onEvent(ShootingIntent.Pause(first))
        assertEquals(TimerStatus.completed, sut.card(first).status)
        now = t0.plusSeconds(21)
        sut.tick(now)
        assertNull(sut.failureNotice.value)
        now = t0.plusSeconds(500)
        for (shown in listOf(sut, relaunched(store) { now })) {
            assertEquals(0, shown.uiState.value.active.size)
            assertEquals(t0.plusSeconds(10), shown.card(first).endDate)
            assertEquals(t0.plusSeconds(20), shown.card(second).endDate)
        }
    }

    @Test
    fun restoreReloadsPersistedWorkspace() {
        val seed = FakeStore()
        val seeder = vm(seed) { t0 }
        seeder.onEvent(ShootingIntent.StartTimer(100.0, identity))
        val saved = seed.saved!!

        val store = FakeStore().apply { toLoad = saved }
        val sut = vm(store) { t0.plusSeconds(40) }
        sut.restore(sut.readPersistedSnapshot())
        assertEquals(1, sut.uiState.value.active.size)
        assertEquals(60.0, sut.uiState.value.active.first().remainingSeconds, 1e-6)
    }

    // PTIMER-73 in-app stop-alarm wiring.

    @Test
    fun soundingAlarmTimerIdReflectsThePlayerAndIsNullWhenSilent() {
        val alarm = FakeAlarmPlayer()
        val sut = vm(FakeStore(), alarmPlayer = alarm) { t0 }
        assertNull(sut.soundingAlarmTimerId.value)

        val id = UUID.randomUUID()
        alarm.simulateSounding(id)
        assertEquals(id, sut.soundingAlarmTimerId.value)
    }

    @Test
    fun stopAlarmStopsThePlayerAndClearsSoundingState() {
        val alarm = FakeAlarmPlayer()
        val sut = vm(FakeStore(), alarmPlayer = alarm) { t0 }
        alarm.simulateSounding(UUID.randomUUID())

        sut.stopAlarm()

        assertEquals(1, alarm.stopCount)
        assertNull(sut.soundingAlarmTimerId.value)
    }

    @Test
    fun stopAlarmDoesNotRemoveTheCompletedTimerOrChangeHistory() {
        val store = FakeStore()
        val alarm = FakeAlarmPlayer()
        var t = t0
        val sut = vm(store, alarmPlayer = alarm) { t }
        sut.onEvent(ShootingIntent.StartTimer(5.0, identity))
        val id = sut.uiState.value.active.first().id
        // Drive to completion so the timer is in history.
        t = t0.plusSeconds(6)
        sut.tick(t)
        alarm.simulateSounding(id)
        val historyBefore = sut.uiState.value.history

        sut.stopAlarm()

        // Sound stopped, but the completed timer/history is untouched.
        assertEquals(historyBefore, sut.uiState.value.history)
        assertTrue(sut.uiState.value.history.any { it.id == id })
    }

    // PTIMER-290: 292 years is the longest span a Long count of nanoseconds holds.
    @Test
    fun extremelyLongTimersSurviveClockChangesAndRelaunch() {
        for (duration in listOf(9.3e9, 30 * 2.0.pow(30), 6.6e14, 1e19, 1e300)) {
            val store = FakeStore()
            var now = t0
            fun sut() = vm(store) { now }
            fun ShootingViewModel.card() = uiState.value.active.single()
            fun assertLeft(card: TimerCardState) {
                assertEquals("time left of $duration", duration, card.remainingSeconds, maxOf(200_000.0, duration * 1e-9))
                TimerAlertPlanner.plan(listOf(card), EnglishAlertWords) { Instant.ofEpochMilli(it).atZone(ZoneOffset.MAX).toString() }
            }

            val first = sut()
            first.onEvent(ShootingIntent.StartTimer(duration, identity))
            assertLeft(first.card())
            now = t0.minusSeconds(86_400)
            first.tick(now)
            assertLeft(first.card())

            fun relaunched(): ShootingViewModel {
                val saved = WorkspaceSnapshotCodec.encode(store.saved!!)
                return sut().also { it.restore(WorkspaceSnapshotCodec.decode(saved)!!) }
            }
            val second = relaunched()
            assertLeft(second.card())
            second.onEvent(ShootingIntent.Pause(second.card().id))
            now = t0
            val third = relaunched()
            assertEquals(TimerStatus.paused, third.card().status)
            assertLeft(third.card())
            third.onEvent(ShootingIntent.Resume(third.card().id))
            assertLeft(third.card())
            third.onEvent(ShootingIntent.Cancel(third.card().id))
            assertEquals(TimerStatus.canceled, relaunched().uiState.value.history.single().status)
        }
    }
}
