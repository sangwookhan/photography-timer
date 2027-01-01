<!-- Copyright © 2026 Sangwook Han -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Timer Lifecycle

| Prefix | Owns |
| --- | --- |
| TIMER | State machine and time semantics |
| TIMER-IDENTITY | What a timer captures at start time |
| TIMER-PERSIST | Persistence and restoration |
| TIMER-SAVE | What happens when a change to a timer cannot be saved |
| TIMER-PAUSE | Automatic cancellation of abandoned paused timers |

## Purpose

A timer represents one camera exposure once the photographer starts it from
a calculator result, Target Shutter, or an explicit manual duration. Its
state is independent of subsequent calculator changes.

## Current behavior

A timer is in exactly one of four states — running, paused, completed,
canceled — and moves between them only along a fixed set of transitions.

## Requirements

### State machine

- **TIMER-001** — A timer is in exactly one of: running, paused, completed,
  or canceled. Completed and canceled are both terminal and distinct from
  each other (an abandoned shot reads as canceled, never as done).
- **TIMER-002** — The only legal transitions are: running ⇄ paused; running
  → completed (wall clock reaches the end); running → canceled; paused →
  canceled. Paused → completed is not a direct transition — a paused timer
  must resume before it can complete.
- **TIMER-003** — A timer's duration is set at creation and shall be
  strictly positive and finite; non-positive, non-finite, or NaN durations
  are rejected before any state is written.
- **TIMER-004** — A paused timer does not consume wall-clock time toward
  completion; its remaining time is exactly the value frozen at pause.
- **TIMER-005** — Resume of a timer that has not been canceled computes
  a new end time as *now + frozen remaining*; the original end time is not preserved across a pause.
- **TIMER-006** — A pause whose remaining time has already reached zero
  short-circuits directly to completed rather than entering a
  zero-remaining paused state.
- **TIMER-007** — Remaining time has one runtime source of truth, computed
  from state (running: end − now, clamped at zero; paused: frozen value;
  terminal: fixed). No surface maintains an independent copy.
- **TIMER-008** — Every running timer is re-evaluated against wall clock on
  a frequent periodic tick (about every 100 ms), which updates only
  timer-display state; it shall never rebuild the calculator or any
  non-timer surface.

### Timer identity

A timer's identity is a bundle of associations describing which shot it
belongs to, captured once at start time and frozen thereafter.

- **TIMER-IDENTITY-001** — A timer's identity is the union of: the managed camera it started from (id and display label as they stood at start time);
  a film descriptor (canonical stock name and profile qualifier, or an
  explicit "no film" marker); and the exposure source that produced its
  duration.
- **TIMER-IDENTITY-002** — The defined exposure sources are: digital result
  (no film selected); film Adjusted Shutter; film Corrected Exposure;
  Target Shutter; and manual (an externally supplied duration). A manual
  timer does not capture any camera or film identity and presents a
  generic basis label rather than borrowing whatever happens to be active.
- **TIMER-IDENTITY-003** — Identity is captured once, at start time, and is
  invariant for the timer's entire lifetime — across running, paused,
  completed, reordered, focused, inspected, and restored states. Later
  changes to the active managed camera, its display name, the active film, or
  the active reciprocity profile shall not retroactively rewrite an
  existing timer's identity.
- **TIMER-IDENTITY-004** — Changing the active ND display notation
  re-renders the basis text of every existing timer — running, paused, or
  terminal — to the new notation immediately; a timer's calculation
  snapshot (the shutter/ND/film/reciprocity values in effect at creation)
  is never fixed to a single notation at creation time.
- **TIMER-IDENTITY-005** — A timer created before a given piece of identity
  or metadata existed does not fail to restore; it degrades to omitting
  that piece of the display, never to an error.

## Persistence and restoration

- **TIMER-PERSIST-001** — The full timer collection shall persist across
  app termination: for every timer, both its runtime state (identity,
  status, timing) and its display presentation (order, display name, basis
  summary) survive a restart.
- **TIMER-PERSIST-002** — The persisted form shall round-trip losslessly.
  An empty collection removes the persisted data entirely rather than
  writing an empty payload.
- **TIMER-PERSIST-003** — On restore: a running timer whose end time has
  already passed restores as completed, with the original end time as the
  completion timestamp (not the restoration moment); a paused timer
  restores with frozen remaining time intact unless it meets the automatic
  cancellation conditions below; a completed timer
  restores with its recorded completion time; a canceled timer restores
  with its recorded cancellation time, unaffected by wall clock.
  Restoration never fires a completion alert or notification. Automatic
  pause cancellation may be explained through the in-app notice defined in
  `timers/alerts.md`; other restoration remains silent.
- **TIMER-PERSIST-004** — A persisted paused timer whose freeze metadata is
  missing or inconsistent is treated as corrupted input and surfaces as
  completed rather than fabricating a plausible-looking timestamp.
- **TIMER-PERSIST-005** — Persisted timer shapes evolve only through
  backward-compatible additions; a snapshot written by an older release
  shall continue to restore correctly, including any status token the
  older release used.
- **TIMER-PERSIST-006** — When the app returns to the foreground, a running
  timer reconciles against wall clock and updates its state if it completed
  during the inactive period. Paused timers are also checked for automatic
  cancellation. Apart from the in-app cancellation notice, this state update is silent; whether and how
  a completion alert may fire is owned by `timers/alerts.md` (ALERT-030),
  not restated here.
- **TIMER-PERSIST-007** — On Android, terminating and relaunching the app
  while a timer is running shall not fail to reopen the app: the running
  timer's state restores on reopen (per TIMER-PERSIST-003), and its
  ongoing-timer notification (`timers/alerts.md`) remains available
  afterward, not merely up to the moment of termination.

## Changes that cannot be saved

- **TIMER-SAVE-001** — A change the photographer asks for — pausing,
  resuming, canceling, or removing a timer, or clearing completed timers —
  shall take effect only once it is saved and can survive relaunch.
- **TIMER-SAVE-002** — When such a change cannot be saved, every timer shall
  stay as it was before the request. A running timer keeps its original end
  time, a paused timer keeps its remaining time and its original resume
  deadline, and a record that was to be removed stays with its display,
  order, and session. Clearing completed timers removes all of them or none.
  Scheduled alerts, the lock-screen surface, and session data shall not
  reflect the failed change. The app shall not repeat the change later by
  itself; the photographer may ask again.
- **TIMER-SAVE-003** — Each failed change shall be explained in an alert that
  says the timer was not changed and why. When the system reports that
  storage is full, the alert shall say there is not enough storage space. For
  any other cause it shall say only that the change could not be saved,
  without guessing. The notice for a new timer that could not be saved
  (SESSION-PERSIST-007 in `timers/shooting-sessions.md`) shall give its
  reason in the same way.
- **TIMER-SAVE-004** — A change that time alone decides — completion at the
  end time and automatic cancellation at the resume deadline — shall not be
  undone or explained when it cannot be saved. Relaunch derives it again with
  its original time under TIMER-PERSIST-003 and TIMER-PAUSE-004. The same
  applies when time had already decided the outcome of a request, such as
  resuming at or after the deadline (TIMER-PAUSE-003). Failure to save that a
  cancellation notice was shown is likewise not explained; ALERT-PAUSE-001 in
  `timers/alerts.md` states its effect.
- **TIMER-SAVE-005** — When it cannot be confirmed whether a change was
  saved, the change shall be treated as not saved under TIMER-SAVE-002 and
  TIMER-SAVE-003. If the app ends before it saves its timers again, relaunch
  shows whichever state was actually kept.
- **TIMER-SAVE-006** — A new timer whose save is still unconfirmed
  (SESSION-PERSIST-007) shall not stop later changes from being saved. Before
  making a change, the system shall check whether that timer was kept. The
  result of this check is separate from the change: it stays even when the
  change then cannot be saved, and "before the request" in TIMER-SAVE-002
  means the state after this check.
  - If it was kept, its start succeeded. It shall appear once, with its
    original start and end times, and TIMER-PAUSE-001 applies to timers
    paused at that start. The requested change is then made, as far as it
    still applies. Clearing completed timers removes only those shown as
    completed when the photographer asked.
  - If it was not kept, its start failed. The change is made, and the next
    start is a new one.
  - If this still cannot be checked, the change fails under TIMER-SAVE-002
    and TIMER-SAVE-003, and the start stays unconfirmed. A request whose
    outcome time has already decided follows TIMER-SAVE-004 instead: a resume
    after the deadline shows the timer as canceled, without a failure alert.

## Automatic cancellation of paused timers

- **TIMER-PAUSE-001** — Successfully starting a new timer cancels all
  existing paused timers. A failed start leaves those paused timers intact.
- **TIMER-PAUSE-002** — Each pause allows two minutes to resume, measured
  from that pause. At or after that deadline the timer becomes canceled,
  even if no other timer is running. The interval is fixed and has no
  user-configurable setting. Reopening the app does not restart the window.
- **TIMER-PAUSE-003** — Before cancellation, resume continues the same timer
  from its frozen remaining exposure time. A resume request at or after
  the two-minute deadline cannot resume the timer, even if the displayed
  state has not refreshed yet. Once canceled, it cannot resume.
- **TIMER-PAUSE-004** — A paused timer that becomes too old while the app
  is away or closed appears as canceled on the next return or launch,
  before the user can resume it. The cancellation timestamp is the
  pause deadline, not the later discovery time. This rule also applies
  to readable paused timers saved by older releases.
- **TIMER-PAUSE-005** — Automatic cancellation preserves the timer record,
  captured identity and remaining exposure time in History across relaunch.
  It does not change other running timers or their completion behavior.

## Non-goals

- Multi-timer selection, batch actions, and runtime timer chaining are not
  specified here. Browsing membership across records is governed by
  `timers/shooting-sessions.md` and does not link timer execution.
- A defined retention policy for completed timers (e.g. "recent items
  only") does not currently exist.
