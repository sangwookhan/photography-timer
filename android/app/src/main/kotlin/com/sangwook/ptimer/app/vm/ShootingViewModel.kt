// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.vm

import com.sangwook.ptimer.app.notify.TimerAlarmPlayer
import com.sangwook.ptimer.app.persistence.AppPersistenceWriter
import com.sangwook.ptimer.app.persistence.PersistenceWriter
import com.sangwook.ptimer.app.timer.TimerWorkspace
import com.sangwook.ptimer.core.timer.TimerIdentity
import com.sangwook.ptimer.core.timer.TimerStatus
import com.sangwook.ptimer.core.timer.WorkspaceTimer
import com.sangwook.ptimer.core.timer.endDate
import com.sangwook.ptimer.core.timer.remainingAtCancel
import com.sangwook.ptimer.core.timer.remainingTime
import com.sangwook.ptimer.core.timer.status
import com.sangwook.ptimer.core.persistence.PersistentWorkspaceSnapshot
import com.sangwook.ptimer.core.persistence.WorkspacePersistenceStoring
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.time.Instant
import java.util.UUID

/** One-way intents the timer workspace UI emits. */
sealed interface ShootingIntent {
    data class StartTimer(val duration: Double, val identity: TimerIdentity) : ShootingIntent
    data class Pause(val id: UUID) : ShootingIntent
    data class Resume(val id: UUID) : ShootingIntent
    data class Cancel(val id: UUID) : ShootingIntent
    data class Remove(val id: UUID) : ShootingIntent
    data class Clone(val id: UUID) : ShootingIntent
    data object ClearCompleted : ShootingIntent
}

/** Read-only display card for one timer. */
data class TimerCardState(
    val id: UUID,
    val order: Int,
    val identity: TimerIdentity,
    val status: TimerStatus,
    val remainingSeconds: Double,
    val endDate: Instant,
    val remainingAtCancelSeconds: Double?,
    /** Total timer duration; drives the mini-timer progress cue (PTIMER-198). */
    val durationSeconds: Double = 0.0,
)

/** Immutable state the timer workspace UI renders. */
data class ShootingUiState(
    val active: List<TimerCardState> = emptyList(),
    val history: List<TimerCardState> = emptyList(),
    val now: Instant = Instant.EPOCH,
)

/** Why the last start or change was not applied (TIMER-SAVE-002). */
data class TimerSaveFailure(val isStart: Boolean, val outOfSpace: Boolean)

/**
 * Owns the timer workspace: applies one-way [ShootingIntent]s, exposes an
 * immutable [ShootingUiState] via [StateFlow], and reconciles on tick. Starts
 * and changes take turns in [scope]: each is saved first and shown only once
 * saved, otherwise [failureNotice] says why (TIMER-SAVE). A fresh-UUID supplier
 * and clock are injected so the type is deterministic and unit-testable without
 * Android.
 *
 * Not an `androidx.lifecycle.ViewModel` subclass so it instantiates trivially
 * in JVM unit tests; [ShootingAppViewModel] holds it across recompositions and
 * Activity recreations (PTIMER-223).
 *
 * Store writes are handed to [persistenceWriter] so the store's blocking bridge
 * never runs on the main thread (PTIMER-217). The default is the process-wide
 * single writer, so every state-holder generation shares one ordered writer —
 * a stale generation cannot leak a scope or race a newer one. Tests inject a
 * synchronous writer to keep persistence assertable.
 */
class ShootingViewModel(
    private val store: WorkspacePersistenceStoring,
    private val scope: CoroutineScope,
    private val clock: () -> Instant = { Instant.now() },
    private val idProvider: () -> UUID = { UUID.randomUUID() },
    private val alarmPlayer: TimerAlarmPlayer,
    private val persistenceWriter: PersistenceWriter = AppPersistenceWriter,
) {
    private val workspace = MutableStateFlow(TimerWorkspace())
    private val now = MutableStateFlow(clock())

    /** Held by the restore or change in progress; the others wait in press order. */
    private val turns = Mutex()

    private val _uiState = MutableStateFlow(render(workspace.value, now.value))
    val uiState: StateFlow<ShootingUiState> = _uiState.asStateFlow()

    private val _failureNotice = MutableStateFlow<TimerSaveFailure?>(null)

    /** The failure to explain to the user, until [dismissFailureNotice]. */
    val failureNotice: StateFlow<TimerSaveFailure?> = _failureNotice.asStateFlow()

    fun dismissFailureNotice() {
        _failureNotice.value = null
    }

    /**
     * The timer whose alarm is currently sounding (or null). The UI shows a
     * stop-alarm state on the matching mini timer / row and stops the alarm on
     * tap via [stopAlarm] (PTIMER-73).
     */
    val soundingAlarmTimerId: StateFlow<UUID?> get() = alarmPlayer.soundingTimerId

    /** Stops the sounding alarm. Sound only — the completed timer is untouched. */
    fun stopAlarm() {
        alarmPlayer.stop()
    }

    /** True while at least one timer is running (the coordinator ticks then). */
    val hasRunningTimers: Boolean get() = workspace.value.hasRunning

    /**
     * Reads the persisted workspace snapshot. This is the only blocking step of
     * restore; the store bridge blocks the calling thread, so call it off the
     * main thread (PTIMER-217) and hand the result to [restore], which applies
     * it on the main thread. A failing read degrades to `null` (empty restore).
     */
    fun readPersistedSnapshot(): PersistentWorkspaceSnapshot? =
        runCatching { store.loadSnapshot() }.getOrNull()

    /**
     * Restores what [read] returns. Takes its turn like any change, so a start
     * pressed meanwhile joins the stored timers instead of replacing them.
     */
    fun restoreInTurn(read: suspend () -> PersistentWorkspaceSnapshot?) {
        scope.launch { turns.withLock { restore(read()) } }
    }

    /**
     * Applies a snapshot read by [readPersistedSnapshot], reconciling against
     * the current time. Pure state work (no blocking read) — runs on the main
     * thread. A `null` snapshot (nothing persisted, or a failed read) leaves the
     * empty initial state untouched.
     */
    fun restore(snapshot: PersistentWorkspaceSnapshot?) {
        if (snapshot == null) return
        val n = clock()
        show(TimerWorkspace(snapshot.restore(n)).reconciled(n), n)
        persistTimeDecided()
    }

    /**
     * Applies [intent] as of this moment, once every earlier one is saved or
     * refused. Returns immediately.
     */
    fun onEvent(intent: ShootingIntent) {
        val pressedAt = clock()
        scope.launch { turns.withLock { change(intent, pressedAt) } }
    }

    /** Saves the change, then shows it; a failed save changes nothing (TIMER-SAVE-001/002). */
    private suspend fun change(intent: ShootingIntent, pressedAt: Instant) {
        val current = workspace.value.reconciled(pressedAt)
        val next = when (intent) {
            is ShootingIntent.StartTimer -> current.start(idProvider(), intent.duration, intent.identity, pressedAt)
            is ShootingIntent.Pause -> current.pause(intent.id, pressedAt)
            is ShootingIntent.Resume -> current.resume(intent.id, pressedAt)
            is ShootingIntent.Cancel -> current.cancel(intent.id, pressedAt)
            is ShootingIntent.Remove -> current.remove(intent.id)
            is ShootingIntent.Clone -> current.clone(intent.id, idProvider(), pressedAt)
            is ShootingIntent.ClearCompleted -> current.clearCompleted()
        }
        if (next == current) {
            // Nothing left to change; the timer may have finished just before the press.
            applyTimeDecided(current, clock())
            return
        }
        val error = save(next)
        if (error == null) {
            // Not reconciled here: even a very short timer is shown running
            // once, which its completion alert depends on. The next tick completes it.
            show(next, clock())
        } else {
            _failureNotice.value = TimerSaveFailure(
                isStart = intent is ShootingIntent.StartTimer || intent is ShootingIntent.Clone,
                outOfSpace = isOutOfSpace(error),
            )
        }
    }

    /** Wall-clock tick from the coordinator: re-render and auto-complete. */
    fun tick(n: Instant) {
        // A change being saved was made from the current timers. Completing one
        // now would be overwritten by it, so the next tick does it, with the
        // same completion time.
        if (turns.isLocked) show(workspace.value, n) else applyTimeDecided(workspace.value.reconciled(n), n)
    }

    /** Time decides completion, so it does not wait for its save (TIMER-SAVE-003). */
    private fun applyTimeDecided(reconciled: TimerWorkspace, n: Instant) {
        val completionsChanged = reconciled != workspace.value
        show(reconciled, n)
        if (completionsChanged) persistTimeDecided()
    }

    private fun show(ws: TimerWorkspace, n: Instant) {
        workspace.value = ws
        now.value = n
        publish()
    }

    private fun publish() {
        _uiState.value = render(workspace.value, now.value)
    }

    /**
     * Writes [next] on the shared ordered writer (PTIMER-217) and waits for the
     * outcome: null when saved, otherwise the error. A write already handed over
     * finishes even if this owner goes away while waiting.
     */
    private suspend fun save(next: TimerWorkspace): Throwable? {
        val snapshot = PersistentWorkspaceSnapshot.from(next.timers)
        val outcome = CompletableDeferred<Throwable?>()
        persistenceWriter.submit {
            outcome.complete(runCatching { store.saveSnapshot(snapshot) }.exceptionOrNull())
        }
        return outcome.await()
    }

    private fun persistTimeDecided() {
        val snapshot = PersistentWorkspaceSnapshot.from(workspace.value.timers)
        persistenceWriter.submit {
            // A lost write needs no alert: a relaunch completes the same timers
            // at the same times.
            runCatching { store.saveSnapshot(snapshot) }
        }
    }

    private fun render(ws: TimerWorkspace, n: Instant): ShootingUiState =
        ShootingUiState(
            active = ws.active().map { card(it, n) },
            history = ws.history().map { card(it, n) },
            now = n,
        )

    private fun card(wt: WorkspaceTimer, n: Instant): TimerCardState = TimerCardState(
        id = wt.id,
        order = wt.order,
        identity = wt.identity,
        status = wt.state.status,
        remainingSeconds = wt.state.remainingTime(n),
        endDate = wt.state.endDate,
        remainingAtCancelSeconds = wt.state.remainingAtCancel,
        durationSeconds = wt.state.duration,
    )
}

/** The system's own words for a full storage, the same in every language. */
private fun isOutOfSpace(error: Throwable): Boolean =
    error.message?.contains("No space left on device") == true
