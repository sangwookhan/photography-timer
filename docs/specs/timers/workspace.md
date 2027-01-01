<!-- Copyright © 2026 Sangwook Han -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Timer Workspace

| Prefix | Owns |
| --- | --- |
| WORKSPACE | Timer surfaces (compact dock, full-screen workspace) and ordering |
| WORKSPACE-CARD | Card content in the full-screen workspace |
| WORKSPACE-MINI | The compact dock's mini-timer cards |

## Purpose

A photographer needs to keep preparing the next exposure while earlier
timers continue running, and needs a place to inspect and act on every
timer at once. PTimer splits this across two surfaces: a compact dock that
stays on the shooting screen alongside the calculator for a glanceable
read, and a full-screen Timers workspace, reached from that dock, for full
timer management.

## Current behavior

Timers are presented on two surfaces: a compact dock on the shooting
screen (glanceable; the calculator remains the primary content there), and
a full-screen Timers workspace reached from the dock for inspecting and
acting on every timer at once.

## Requirements

### Surfaces and structure

- **WORKSPACE-001** — Timers are presented on two surfaces: a compact dock
  on the shooting screen (a bottom strip or an adaptive side rail;
  calculator remains primary), and a full-screen Timers workspace showing
  the full timer list. The full-screen workspace is a separate destination,
  not a partial-height overlay of the shooting screen. Sessions that remain
  only because of a note also appear in History under SESSION-BROWSE-006.
- **WORKSPACE-002** — Both surfaces are projections of the same runtime
  timer collection; neither shall maintain a separate copy of timer state
  or independently reorder timers. A session entry in History is not a
  timer and shall not be represented by a substitute timer record.
- **WORKSPACE-003** — Tapping a compact card opens the full-screen Timers
  workspace with that timer's relevant section already in focus (its
  active or terminal group, as applicable), directly without an
  intermediate expanded bottom list. Closing the workspace returns
  to the shooting screen; opening or closing it never itself mutates any
  timer's state.
- **WORKSPACE-004** — The bottom compact strip supports horizontal browsing;
  the side rail uses the bounded visible set defined by WORKSPACE-033.
  The shooting layout may reflow, but ordinary shooting at device-default
  font size on supported windows shall require no vertical scrolling of
  the main content or its regions, as governed by SHELL-057/058 in
  `cross-cutting/presentation.md`. The calculator and compact timer
  presence shall remain visible and usable without opening full timer
  management. Reflow shall not change timer state or ordering.

### Ordering

- **WORKSPACE-010** — Active timers (running and paused, not separated from
  each other) order most-recently-created first.
- **WORKSPACE-011** — Terminal timers (completed and canceled) order by
  terminal time, most recent first, and are presented behind the active
  group. Session entries take their place among them under
  SESSION-BROWSE-007 without changing the relative order of timers.
- **WORKSPACE-012** — Ties resolve deterministically so ordering never
  appears unstable to the user.
- **WORKSPACE-013** — Focusing a timer (tapping its card to inspect it more
  closely) is presentation state only; it never reorders, pauses, resumes,
  or otherwise mutates any timer.

- **WORKSPACE-014** — Session identification and navigation follow
  `timers/shooting-sessions.md`. Session browsing shall preserve the History
  ordering defined by WORKSPACE-011 and WORKSPACE-012, even when records
  from different sessions interleave. In a build where shooting sessions
  are off (SESSION-AVAIL-003 in that file), session entries and the History
  card are absent, so the session parts of WORKSPACE-001, WORKSPACE-002,
  WORKSPACE-011, and WORKSPACE-036 do not apply and History holds timers
  only.

### Full-screen workspace actions

- **WORKSPACE-020** — Each timer row in the full-screen workspace shows state,
  remaining and total time, and state-appropriate inline actions: running
  exposes pause and start-new; paused exposes resume, start-new, cancel,
  and remove; completed/canceled exposes start-again (repeat) and remove.
- **WORKSPACE-021** — *Repeat Shot* from an active row starts a fresh
  timer from the same setup and full duration. A running source continues
  unchanged. A paused source is canceled and kept in History under the
  automatic pause cancellation policy.
- **WORKSPACE-022** — *Cancel*, from a paused row, stops the timer and
  keeps it as a canceled record; it does not delete it. This is distinct
  from *remove*, which deletes the record entirely.
- **WORKSPACE-023** — *Start again* (repeat), from a terminal row, creates
  a new timer from the record's captured setup and full duration, leaving
  the source terminal record untouched.

- **WORKSPACE-024** — Every Start or Repeat Shot entry point warns
  before starting that all paused timers will be canceled when any exist.
  This includes Repeat Shot from running or History records, whose source
  remains intact. A separate confirmation step is not required.


### Compact dock

- **WORKSPACE-030** — Compact timer cards show a primary remaining-time line (the
  dominant signal), a status icon, total duration in the short form of
  EXPOSURE-060 (`calculator/exposure.md`), and a multi-layered progress
  indicator; they never show a destructive action.
- **WORKSPACE-031** — A layered progress indicator conveys footprint at
  multiple time scales so both a short and a long timer feel responsive; the
  visible layer count is gated by total duration, and only the status icon
  (never a progress bar) may pulse for an active running timer.

- **WORKSPACE-032** — The compact summary shall use a side rail on folded
  wide outer-display layouts to preserve main shooting height. It shall
  also move to the side when a bottom strip would prevent the applicable
  shooting arrangement from fitting. When bottom placement fits without
  violating the presentation contract, the bottom strip remains available.
  Only one compact summary shall be visible at a time.
- **WORKSPACE-033** — The side rail shows at most three timer cards in the
  same order as the bottom summary and full workspace. If reserved space
  permits fewer complete readable cards, show fewer rather than clip or
  compress required card information. Remaining timers are represented
  by the existing overflow entry, which opens full-screen management.
  The rail itself shall not require vertical scrolling. Tapping a card
  follows WORKSPACE-003; no separate partial-height management mode exists.
- **WORKSPACE-034** — On iOS, a side rail may use the available side area
  below or beside system-reserved regions without overlapping the camera,
  Dynamic Island, status, navigation, or system controls. Its side and
  available length shall follow actual system geometry rather than an
  unconditional right-edge rule. On Android, reserve a trailing column
  within the app's usable content and keep it clear of system insets.
  Both platforms show the same summary information and full-screen entry.
- **WORKSPACE-035** — Moving between bottom and side summaries shall not
  change timer identity, order, runtime, or the full-screen destination.
  Cards and overflow entries shall remain fully visible and tappable,
  including when folds or system regions change. Rail tap shall not
  briefly reveal an expanded bottom list before full-screen navigation.
- **WORKSPACE-036** — When there are no timers and History contains at
  least one session entry, the compact summary shall show a single History
  card in place of timer cards, in the bottom strip or side rail as
  applicable. Tapping it opens the full-screen workspace at History. The
  card shall have an accessible name and button role. It shall not appear
  while any timer exists or when History has no session entry.

## Card content (full-screen workspace)

- **WORKSPACE-CARD-001** — A card's title identifies camera and film; film
  name and duration shall not repeat on the second line.
- **WORKSPACE-CARD-002** — The second line reads "`<source label> <final
  exposure value>`" in the full form of EXPOSURE-060 (e.g. "Reciprocity
  01:41 (101s)"), where the source label names which exposure value
  produced the duration (Calculated / Adjusted Exposure / Reciprocity / Target Exposure).
  A timer started from film Adjusted Shutter whose captured record shows that
  no ND contributed — its auxiliary items account for the whole captured
  total — shall read **Exposure without ND** / **ND 제외 노출** instead of
  Adjusted Exposure. A record without a captured filter list, as older
  timers may have, shall keep Adjusted Exposure. This surface's
  reciprocity-sourced label reads "Reciprocity," shorter than the "Corrected
  Exposure" label used on the main result card and Reciprocity Details.
- **WORKSPACE-CARD-003** — A basis line shows calculation inputs only
  (e.g. base shutter, ND, adjusted value), rendered in the currently active
  ND notation, and does not repeat the final exposure value already shown on
  the second line. Its times use the short form of EXPOSURE-060.
- **WORKSPACE-CARD-004** — A running or paused timer's primary value is the
  remaining time with a "left" qualifier, right-aligned; it is never shown
  as a slash-separated duration pair.
- **WORKSPACE-CARD-005** — A canceled timer's primary value is the plain
  terminal label "Canceled" — never combined with the remaining-at-cancel
  duration into one string (e.g. not "Canceled · 51s left"). The
  remaining-at-cancel duration is shown separately, in the form of
  WORKSPACE-MINI-008, as secondary/meta information on its own line; both pieces of information remain visible,
  they are just not merged into a single field. The exact typography/layout
  of the secondary line is a presentation design choice, not specified
  further here.
- **WORKSPACE-CARD-006** — A completed timer's primary value reads "Done",
  identically in compact and full-screen presentation.
- **WORKSPACE-CARD-007** — A long primary value (e.g. a multi-hour
  remaining time) remains legible on one line without dominating the card.

- **WORKSPACE-CARD-008** — An automatically canceled paused timer appears
  in History as Canceled, with its remaining exposure time shown separately
  under WORKSPACE-CARD-005. The remaining time stays readable on narrow
  screens and at accessibility text sizes without growing the cell.
  The record has no resume action.

- **WORKSPACE-CARD-009** — While paused, the timer card shows the time
  left to resume as a countdown, separately from frozen remaining exposure
  time. The accompanying text explains that the timer will be canceled if
  not resumed, for example, "Resume within 2:00 or this timer will be
  canceled." The countdown decreases while exposure time stays frozen.
  At expiration the card shows Canceled rather than a resumable zero-time
  countdown. The displayed rounding never extends resume eligibility.

- **WORKSPACE-CARD-010** — Timer cells retain their existing dimensions
  throughout use under the same viewport and text-size settings. Countdown
  updates, running, paused, completed and canceled states, focus and alarm
  feedback shall not change a cell's width or height. Resume and cancellation
  information shall fit within existing layout slots, without additional
  status-dependent rows or hidden action controls.

- **WORKSPACE-CARD-011** — Repeating a paused timer first opens a
  full-height slot at the top of Active while the original card moves
  toward History as Canceled, retaining its identity. The new card fades
  into that slot after the original moves. If the slot is outside the
  viewport, reveal it after scrolling to Active and briefly mark it New.
  Use the same New cue when the slot is already visible. Preserve cell
  dimensions and avoid overlapping card content during reveal. With
  reduced motion enabled, use a brief fade and omit animated scrolling.
  Ordinary countdown updates do not trigger the transition.
- **WORKSPACE-CARD-012** — When the photographer cancels a timer, the
  card visibly changes to Canceled as it moves to History. Keep the
  existing card dimensions and use a brief fade for the changed value.
  The History heading and its controls move with the list.


## Mini timer (compact dock card)

- **WORKSPACE-MINI-001** — A mini timer card shows, at minimum: a state
  indicator, the primary remaining/terminal value, a film cue, and a camera
  badge. It does not show a calculation basis or ND value — it stays
  compact by design.
- **WORKSPACE-MINI-002** — The state indicator is a meaningful icon
  distinguishing running / paused / done / canceled, with an accessible
  text equivalent — never a plain color dot, so state is not conveyed by
  color alone.
- **WORKSPACE-MINI-003** — While running or paused, the mini shows a thin
  layered progress indicator; a terminal (done/canceled) mini shows none, so
  active-vs-terminal is visually distinguishable from the icon and the
  presence/absence of progress together.
- **WORKSPACE-MINI-004** — A terminal mini shows an explicit "Done" or
  "Canceled" value with a relative-time sub-cue, rather than a raw duration.
- **WORKSPACE-MINI-005** — A long film name truncates with an ellipsis
  rather than wrapping; a timer with no film shows a "No film" fallback.
- **WORKSPACE-MINI-006** — Minis beyond the visible set collapse into one
  compact overflow tile; tapping it opens the full-screen workspace
  scrolled to the relevant section — Active when a running or paused
  timer exists, otherwise History (which covers both completed and
  canceled timers) — rather than focusing a specific hidden timer.
  > ⚠ **Known implementation bug, not fixed in this docs-only change** —
  > the overflow tap's active-vs-history routing currently tests
  > "status is not completed" rather than "status is running or paused,"
  > so a canceled-only overflow can incorrectly route to Active instead
  > of History. Flagged as a follow-up; the intended contract above is
  > what this requirement documents.
- **WORKSPACE-MINI-007** — iOS and Android mini timers present equivalent
  information (icon/state, cues, progress, terminal value, camera badge,
  overflow), even where concrete icon glyphs differ between platforms —
  that glyph difference is an accepted, intentional divergence, not a
  parity gap.
- **WORKSPACE-MINI-008** — The time left on a compact card uses one form on
  iOS and Android:

  | Time left | Form | Example |
  | --- | --- | --- |
  | Under 10 s | seconds, rounded to one decimal | `9.6s` |
  | 10 s up to 1 minute | whole seconds | `25s` |
  | 1 minute up to 1 hour | `MM:SS` | `03:07` |
  | 1 hour up to 1 day | `HH:MM:SS` | `02:39:04` |
  | 1 day and above | the two largest non-zero units | `4d 6h`, `1mo 27d` |

  From 10 s, smaller parts are dropped rather than rounded up, so 2 h 39 min
  4.557 s reads `02:39:04`. Months read `mo` and minutes `m`, never the same
  text. A time just under 10 s may round to `10.0s`. At device-default font
  size the value is shown whole on one line in the bottom strip and the side
  rail; it is never cut, with or without an ellipsis. Android enlargement
  follows SHELL-023 in `cross-cutting/presentation.md`. The full-screen
  card keeps the exact time left of a running or paused timer.

## Non-goals

- Notification grouping or per-timer-kind audio variation for background
  completions; not currently specified (see `timers/alerts.md`).
