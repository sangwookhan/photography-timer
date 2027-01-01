<!-- Copyright © 2026 Sangwook Han -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Reset

## Purpose

Reset clears the active camera's shooting setup. Because this is
destructive, a single accidental tap must never clear it.

## Current behavior

Reset is reached from the title row of the bordered **Shooting setup**
group, which holds the settings it clears. The camera name sits in its own
row above that group. Activating Reset opens a confirmation surface offering
one explicit destructive choice, `Reset settings`, plus Cancel; nothing is
cleared until the destructive choice is chosen.

## Requirements

### Confirmation gate

- **RESET-001** — The system shall present a single Reset entry point on the
  active camera's page.
- **RESET-002** — Activating Reset shall not clear any shooting setup
  immediately. It shall first present a confirmation surface offering one
  explicit destructive choice and a Cancel option.
- **RESET-003** — Canceling, or dismissing the confirmation surface without
  choosing an option, shall leave the active camera's setup unchanged.
- **RESET-004** — The Reset entry point shall be shown only while the active
  camera has something a reset would clear — a non-default film, ND, base
  shutter, or Target Shutter, any mounted auxiliary filter (including a
  zero-contribution Record-only GND), or a non-default calculator input. Camera names and camera-list membership
  shall not make Reset visible. Selected Filter Sets alone shall not make Reset
  visible. Empty and Standard 0 ND wheels alone shall not make Reset visible.
  While the camera's calculator state is already at defaults with no auxiliary
  selection, Reset shall not be shown.

- **RESET-005** — Reset shall have a visible button surface (background or
  border), not plain action text alone. It shall sit at the trailing end of
  the Shooting setup group's title row (RESET-006), not in the camera name
  row. The camera name row shall sit above the group and hold the camera name,
  the note action (SESSION-NOTE-014 in `timers/shooting-sessions.md`), and the
  global Settings menu, with the two actions together at the trailing end in
  that order, with distinct non-overlapping targets and ordinary gaps. A long
  camera name shall truncate before it displaces either action. Showing or
  hiding Reset shall not move or resize any other control or row. In a build
  where shooting sessions are off (SESSION-AVAIL-003), the row holds the
  camera name and Settings only; RESET-006 and RESET-009 then apply without
  the note action.

### Shooting setup group

- **RESET-006** — The shooting screen shall enclose film selection with its
  model choice, Target Shutter, Base Shutter, and the filter controls in one
  visibly bordered group titled **Shooting setup** (Korean **촬영 설정**). The
  title shall be shown whether or not Reset is shown. The camera name, note
  action, Settings, exposure results, and timers shall stay outside the group.
- **RESET-007** — Every shooting value set in the group shall be one that
  Reset clears under RESET-011. The group may also hold the actions and
  readings that belong to those values: Select Filters, Plus, the filter
  status row, and the Target Shutter timer action. The Filter Set selection
  and remembered Plus source reached through them stay unchanged under
  RESET-011. The Stops / OD / ND notation selector also stays in the
  wheel-title row under FILTER-FLOW-002 in `calculator/filter-sets.md`; Reset
  shall not change the notation, which is an app-wide display setting (ND-003
  in `calculator/nd-filters.md`).
- **RESET-008** — Where an arrangement must place film selection and the other
  inputs in separate regions (the tabletop presentation in SHELL-062,
  `cross-cutting/presentation.md`), the group shall appear as two bordered
  parts. The part holding film selection shall carry the title and the single
  Reset entry point, which still clears the inputs in both parts. The other
  part shall show no second title or Reset, and shall be identified to
  assistive technology as part of Shooting setup. Every other arrangement
  shall keep the group in one piece.
- **RESET-009** — With a film selected, the camera name, note action, Settings,
  and Reset shall be on screen, unobscured, and operable without scrolling, at
  every system text size on every supported window, under SHELL-020 and
  SHELL-057 in `cross-cutting/presentation.md`. Their targets shall not overlap
  each other or the film selection target. The camera name may truncate under
  RESET-005.

### Reset choice

- **RESET-010** — The confirmation surface shall offer one destructive choice,
  worded identically on both platforms: **"Reset settings"**.
- **RESET-011** — Choosing "Reset settings" shall clear the active camera's
  selected film and reciprocity profile, ND filter stack, every auxiliary
  filter selection, base/adjusted shutter, exposure scale mode, and Target
  Shutter, restoring each to the shipping default, and shall turn the camera's
  ND back on (`calculator/filter-sets.md`, FILTER-ND-OFF-006). Auxiliary
  selections shall
  clear regardless of contribution, including Record-only GND. The camera's
  selected Filter Sets shall remain selected; Reset shall not delete or modify
  global Filter Sets or Filter Items. The remembered Plus Filter Source shall
  remain unchanged while that source exists. The camera name, list position,
  pager inclusion, and identity shall be preserved.
- **RESET-012** — RETIRED. Reset does not change a managed camera's name.
- **RESET-013** — The destructive choice shall use a destructive
  (warning/error) visual treatment, consistent with other destructive
  confirmations in the app.

### Platform parity

- **RESET-020** — iOS and Android shall expose identical reset semantics: one
  settings-only path that preserves camera-list state and names. Neither
  platform shall offer a reset capability the other does not.
- **RESET-021** — The Reset choice label shall be identical text on both
  platforms.
- **RESET-022** — The Reset entry point's visibility rule (RESET-004) shall
  be identical on both platforms.

## Scope

- Reset acts on the active camera only; other cameras are unchanged.
- Existing running, paused, completed, or canceled timers are unchanged by
  Reset.
- Reset does not delete custom reciprocity profiles or global preferences.

## Non-goals

- An undo-after-reset affordance. The confirmation step is the only
  mitigation for an accidental tap.
- Expanding what a reset clears beyond the fields in RESET-011.
- A shared cross-platform localization resource for the Reset choice label
  (RESET-021 only requires the literal text to match; how it is delivered
  is an implementation concern).
