// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.timer

import com.sangwook.ptimer.core.timer.TimerIdentity
import com.sangwook.ptimer.core.timer.TimerState
import com.sangwook.ptimer.core.timer.TimerStatus
import com.sangwook.ptimer.core.timer.WorkspaceTimer
import com.sangwook.ptimer.core.timer.canceled
import com.sangwook.ptimer.core.timer.endDate
import com.sangwook.ptimer.core.timer.pausing
import com.sangwook.ptimer.core.timer.plusSecondsDouble
import com.sangwook.ptimer.core.timer.resume
import com.sangwook.ptimer.core.timer.status
import com.sangwook.ptimer.core.timer.updatingStatus
import java.time.Instant
import java.util.UUID

/**
 * Pure, immutable timer workspace: the single-owner collection of timers the
 * ViewModel mutates. This is the sole owner of display ordering (PTIMER-194):
 * [active] and [history] emit the final presentation order, and every UI
 * surface consumes them verbatim without re-sorting or reversing.
 *
 * The policy mirrors the iOS `TimerWorkspaceOrdering` (Timer spec §6): active
 * timers (running + paused, one group) lead in LIFO-by-creation order — highest
 * [WorkspaceTimer.order] first — and history (completed + canceled, one group)
 * follows by terminal stamp descending. A final `id` tie-break keeps the order
 * deterministic even when creation counters or terminal stamps collide. Keying
 * active on the monotonic [WorkspaceTimer.order] rather than the start instant
 * means a running/paused transition (which preserves start date) never moves a
 * card, and near-simultaneous starts still order deterministically.
 *
 * Pure value type: every mutation returns a new workspace, and a fresh id is
 * supplied by the caller so this stays deterministic and testable.
 */
data class TimerWorkspace(val timers: List<WorkspaceTimer> = emptyList()) {

    val hasRunning: Boolean get() = timers.any { it.state.status == TimerStatus.running }

    fun start(id: UUID, duration: Double, identity: TimerIdentity, now: Instant): TimerWorkspace {
        val state = TimerState.Running(id, duration, startDate = now, endDate = now.plusSecondsDouble(duration))
        // Stable creation-order number (iOS RunningTimerItem.order): one past the
        // highest order in play, so new timers (incl. Clone) keep climbing
        // and the value survives deletion/sorting/restore.
        val order = (timers.maxOfOrNull { it.order } ?: 0) + 1
        return copy(timers = timers + WorkspaceTimer(state, identity, order))
    }

    // Each applies only to the state its button is shown for, so a second press
    // that was waiting behind the first changes nothing.
    fun pause(id: UUID, now: Instant) =
        transform(id) { if (it.status == TimerStatus.running) it.pausing(now) else it }
    fun resume(id: UUID, now: Instant) =
        transform(id) { if (it.status == TimerStatus.paused) it.resume(now) else it }
    fun cancel(id: UUID, now: Instant) = transform(id) { it.canceled(now) }

    fun remove(id: UUID): TimerWorkspace = copy(timers = timers.filterNot { it.id == id })

    /**
     * Clone (iOS clone): starts a new running timer with the same duration +
     * identity as the source, from ANY state. The source is left untouched —
     * cancellation is never implicit; the user cancels a timer explicitly.
     */
    fun clone(id: UUID, newID: UUID, now: Instant): TimerWorkspace {
        val source = timers.firstOrNull { it.id == id } ?: return this
        return start(newID, source.state.duration, source.identity, now)
    }

    /**
     * Clear (iOS clearCompletedTimers): removes completed records only;
     * canceled history is preserved.
     */
    fun clearCompleted(): TimerWorkspace =
        copy(timers = timers.filterNot { it.state.status == TimerStatus.completed })

    /** Advances running timers to completed when their end has passed. */
    fun reconciled(now: Instant): TimerWorkspace =
        copy(timers = timers.map { wt -> wt.copy(state = wt.state.updatingStatus(now)) })

    fun active(): List<WorkspaceTimer> = timers
        .filter { it.state.status == TimerStatus.running || it.state.status == TimerStatus.paused }
        .sortedWith(compareByDescending<WorkspaceTimer> { it.order }.thenBy { it.id.toString() })

    fun history(): List<WorkspaceTimer> = timers
        .filter { it.state.status == TimerStatus.completed || it.state.status == TimerStatus.canceled }
        .sortedWith(
            compareByDescending<WorkspaceTimer> { it.state.endDate }
                .thenByDescending { it.order }
                .thenBy { it.id.toString() },
        )

    private fun transform(id: UUID, change: (TimerState) -> TimerState): TimerWorkspace =
        copy(timers = timers.map { if (it.id == id) it.copy(state = change(it.state)) else it })
}
