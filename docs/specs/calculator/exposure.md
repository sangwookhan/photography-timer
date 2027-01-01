<!-- Copyright © 2026 Sangwook Han -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Exposure Calculator

## Purpose

The calculator converts a camera-metered Base Shutter and an ND value into
the shutter duration the photographer should use, in stop-space arithmetic.
Film reciprocity is applied afterward and is specified separately in
`reciprocity/calculation.md`.

## Current behavior

The current release scope covers two of the model's four possible exposure
variables — Shutter and ND. Aperture and ISO are out of scope for the
current release (see Non-goals).

## Requirements

### Domain model

- **EXPOSURE-001** — The system shall maintain two distinct shutter values:
  Base Shutter (the metered exposure, before any adjustment) and Output
  Shutter (the value after ND adjustment and, when a film is selected,
  reciprocity correction). While a camera's ND is off (`filter-sets.md`,
  FILTER-ND-OFF-001), that adjustment leaves the ND wheels out. Timer
  creation shall use the Output Shutter (or,
  in film workflow, the further-corrected value); Base Shutter is never used
  directly to start a timer.
- **EXPOSURE-002** — Workflow mode shall be determined entirely by film
  selection state, with no separate mode toggle: no film selected is digital
  workflow (the ND-adjusted Output Shutter is the final shooting value,
  reciprocity inactive); a film selected is film workflow (the
  reciprocity-corrected exposure becomes the primary shooting value).
- **EXPOSURE-003** — In film workflow, the Corrected Exposure row shall
  remain visible in every state, including states that carry non-quantified
  guidance rather than a number.
- **EXPOSURE-004** — A Clear action removes the film selection (returning
  to digital workflow) without altering Base Shutter or ND. It lives on the
  calculator screen's own header/mode strip, not inside the film picker
  sheet, and does not appear when no film is already selected.

### Stop-based math

- **EXPOSURE-010** — All exposure adjustment shall be computed in stop space
  (base-2 logarithmic): `output_seconds = base_seconds × 2^stops`.
- **EXPOSURE-011** — ND adjustment shall support both directions: forward
  (given Base Shutter and a stop count, compute Output Shutter) and reverse
  (given Base Shutter and a target Output Shutter, compute the required stop
  count). Both directions shall use the same stop-space math.
- **EXPOSURE-012** — The system shall reject calculation inputs that would
  produce a non-finite result (overflow / NaN), surfacing a typed failure
  rather than a number that could mislead.

### Base Shutter values

- **EXPOSURE-020** — Base Shutter shall be entered only from a fixed
  one-third-stop densified ladder (55 entries spanning 1/8000 s to 30 s),
  rendered with conventional camera-facing labels: sub-1 s values as
  reciprocal fractions (never carrying an "s" suffix), values at or above
  1 s as integer or decimal seconds. Free-form numeric entry shall not be
  accepted.
- **EXPOSURE-021** — The calculated (precise) output value and the
  displayed notation (EXPOSURE-060) shall be kept distinct: the display may
  round, while calculation, comparison, persistence and timer use keep the
  exact value.

### Snap-to-full-stop rule

- **EXPOSURE-030** — In the shipping one-third-stop exposure scale, no
  snapping to a coarser ladder shall occur; the calculated value is reported
  directly. No other exposure scale is user-facing in the current release
  (see Non-goals).

### Timer eligibility

- **EXPOSURE-040** — In digital workflow, a Start Timer action is available
  whenever the calculator holds a quantified result with a positive, finite
  duration.
- **EXPOSURE-041** — In film workflow, Start Timer eligibility on the
  Corrected Exposure follows the reciprocity result form
  (`reciprocity/calculation.md`): disabled with a guidance hint for a
  non-quantified result with no numeric continuation; enabled, with a
  warning-toned treatment, for a result carrying a numeric continuation
  outside the supported range.
- **EXPOSURE-042** — Changing calculator inputs after a timer has started
  shall not mutate that already-created timer.

### Exposure time notation

- **EXPOSURE-060** — Every exposure time shown to the photographer uses one
  notation, wherever it appears (EXPOSURE-066 lists the exceptions). It has a
  primary value and, in two ranges, the same time in seconds in parentheses.
  The full form shows both; the short form shows the primary value alone.

  | Range | Primary value | Seconds | Full form | Short form |
  | --- | --- | --- | --- | --- |
  | Under 0.01 s | camera shutter speed (EXPOSURE-064) | none | `1/125` | `1/125` |
  | 0.01 s up to 1 s | camera shutter speed (EXPOSURE-064) | three decimals | `1/15 (0.069s)` | `1/15` |
  | 1 s up to 60 s | seconds, at most one decimal | none | `3.3s` | `3.3s` |
  | 60 s up to 1 hour | `MM:SS` | whole seconds | `03:20 (200s)` | `03:20` |
  | 1 hour up to 1 day | `HH:MM:SS` | whole seconds | `09:42:00 (34920s)` | `09:42:00` |
  | 1 day and above | day scale (EXPOSURE-061) | none | `≈2mo` | `≈2mo` |

  From 1 s up to 60 s, a zero decimal is dropped (`12s`, not `12.0s`).
  Rounding ties go up (0.0625 s reads `1/15 (0.063s)`). A time
  of 1 s or longer takes its range after rounding, so 59.97 s reads
  `01:00 (60s)`, never `60s` or `00:60`.
- **EXPOSURE-061** — At or above 1 day, the primary value is one coarsened
  bucket, not a raw day count, so it isn't dominated by sub-day noise: 1–29
  days shows a plain day count (e.g. `29d`); 30–364 days coarsens to whole
  months, with a remainder-day suffix when non-zero (e.g. `≈1mo`,
  `≈11mo 25d`); 365 days and above coarsens to whole years only, with no
  day-level remainder (e.g. `≈68y`). Month/year buckets use fixed
  30-day/365-day approximations and are marked with a leading `≈` since they
  don't align to calendar months.
- **EXPOSURE-062** — The seconds in parentheses let the photographer check a
  rounded or clock-style value: under 1 s they distinguish times that share
  a shutter speed, and from 60 s they can be compared with manufacturer
  tables, which are usually published in seconds. They are omitted under
  0.01 s, where three decimals no longer represent the value, when they
  would read `1.000s`, from 1 s up to 60 s, and at or above 1 day.
- **EXPOSURE-063** — The displayed (notation) value and the calculated
  (precise) value remain distinct internally (see EXPOSURE-021); downstream
  timer logic always uses the precise value.
- **EXPOSURE-064** — Under 1 s, the primary value is the label of the
  nearest entry on the Base Shutter ladder (EXPOSURE-020), so the time can
  be set on a camera without mental conversion. Nearest means the smallest
  distance in stops from the time to the ladder entry's calculation value,
  not to the number printed in its label; an exact tie uses the longer
  entry. The 1 s entry is a candidate, so a time closer to 1 s than to
  `1/1.3` reads `1s`. A fraction carries no "s" suffix, and this rounding
  alone adds no `≈` marker. A time faster than the ladder's fastest entry
  and more than one-sixth stop from it shows `1/N`, with N rounded to a
  whole number. Examples:

  | Time | Full form |
  | --- | --- |
  | 1/10000 s | `1/10000` |
  | 1/125 s | `1/125` |
  | 0.267 s | `1/4 (0.267s)` |
  | 0.289 s | `1/3 (0.289s)` |
  | 0.8 s | `1/1.3 (0.800s)` |
  | 0.95 s | `1s (0.950s)` |

- **EXPOSURE-065** — The full form is used everywhere except in three narrow
  places, which use the short form: the total duration on a compact timer
  card, the basis line of a timer card, and the condensed one-line summary
  shown when Reciprocity Details is scrolled. The full form applies to:
  - calculator result rows in both workflows;
  - the Reciprocity Details current-result card, sentences the app
    builds around an exposure time, reference tables and comparison tables;
  - the exposure value on a full-screen timer card, and a timer's exposure
    time on the Lock Screen and in notifications;
  - Target Shutter on the main surface and the total in its input sheet;
  - times shown as a result or summary in the custom film editor, including
    previews, reference points and validation messages.
- **EXPOSURE-066** — The notation does not apply to:
  - time left, including the resume countdown and pre-alert text. Time left
    is never shown as a fraction or with parentheses. A year/month/day-plus-
    clock decomposition that omits any zero-value larger unit (e.g. a
    388-day-remaining timer reads `1y 23d HH:MM:SS`) lets a timer reader
    verify the exact time left on the full-screen card. A compact card and
    a canceled record use the shorter form of WORKSPACE-MINI-008
    (`timers/workspace.md`);
  - a selected Base Shutter value, on the wheel and wherever it is shown
    later, which keeps its EXPOSURE-020 label (`25s`, not `23.8s`);
  - values being entered or offered as choices: editable fields, wheels,
    presets, and formula terms and equations;
  - graph axis and marker labels;
  - guidance notes that explain why a reciprocity result has its status,
    such as `Source table ends at 100 sec.`;
  - sentences published by a manufacturer or stored as catalog notes.
- **EXPOSURE-067** — Where text can be styled, the seconds and their
  parentheses are smaller and more subdued than the primary value and follow
  it. When both do not fit on one line, the whole parenthesized part moves to
  the next line; it is never split, truncated or dropped. Where a name and
  a time share one line, such as on the Lock Screen, the name truncates
  before the time does. A surface that
  shows only plain text, such as a notification, uses the same characters
  without the size difference.
- **EXPOSURE-068** — An `≈` that marks a time as approximate for another
  reason (e.g. DETAILS-002 or a result outside published guidance) appears
  once, before the primary value, and covers the whole notation:
  `≈1/3 (0.315s)`. It is not repeated inside the parentheses or added to an
  `≈` from EXPOSURE-061. The same result carries the same marker on the
  calculator result rows and in Reciprocity Details.
- **EXPOSURE-069** — The notation is display only. Changing it does not
  rewrite saved records. A timer saved earlier shows the current notation
  wherever its exact saved time is available; text that was saved without a
  way to rebuild it remains as saved.

## Persistence

- **EXPOSURE-050** — The selected film identity, Base Shutter, ND, and
  exposure scale token are part of each managed camera's persisted state (see
  `shooting/camera-slots.md`).
- **EXPOSURE-051** — On restore, a persisted film id that no longer matches
  any catalog entry drops the selection and falls back to digital workflow,
  rather than crashing or fabricating a film identity. A persisted
  reciprocity-profile override that no longer resolves drops silently and
  the film's primary profile is used instead.
- **EXPOSURE-052** — On restore, Base Shutter and ND values are sanitized
  against the active exposure scale's ladders; an out-of-range or
  unresolvable value falls back to the shipping default rather than
  crashing or silently drifting.
- **EXPOSURE-053** — A snapshot written before the exposure-scale token
  existed continues to restore correctly, defaulting to the shipping
  one-third-stop scale.

## Non-goals

- Aperture and ISO as exposure variables, and the associated Fixed/Derived
  multi-variable state machine, are out of scope for the current release.
- Free-form numeric entry for Base Shutter or ND is not supported; the
  picker ladders are the only entry path.
- A user-facing exposure-scale selector (Full / 1/2 / 1/3 stop). The
  shipping calculator runs only on the one-third-stop scale (EXPOSURE-030);
  a reserved full-stop scale is not user-facing in the current release and
  is not asserted as current behavior here.
