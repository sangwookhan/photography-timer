<!-- Copyright © 2026 Sangwook Han -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# PTimer — Requirements

**Type**: User-scenario-driven requirements document.
**Audience**: Product / engineering / future contributors who need to know what the app shall do.
**Direction of influence**: requirements → behavior contracts → code, one-way. Requirements is normative for product intent; downstream documents may refine how each requirement is specified, structured, or verified. References to downstream documents are navigational only and do not make Requirements depend on those documents. Where a requirement says "the system shall X," the *what* and *why* live here; the *how* is decided downstream.
**Phrasing rule**: every requirement shall describe a *user-visible need* or an *integrity invariant*. Implementation specifics (concrete pixel sizes, refresh intervals, persistence keys, lint rule ids, baseline file names, prop wrapper choices) belong downstream and shall not appear here.

**Document boundary**. This document defines *what the app shall do*. It does not define:

- *how* the system is structured — see `docs/architecture/Architecture.md`;
- *what behavior contracts* realize each requirement — see `docs/specs/`;
- *how* changes are verified — see `docs/verification/Strategy.md`.

When a requirement states a non-functional obligation (e.g. determinism, persistence stability), the obligation lives here; the mechanism that achieves it lives in the relevant downstream document.

---

## 1. Personas

### 1.1 Long-exposure photographer (primary)

A photographer who shoots long exposures with ND filters. Works on a tripod, often outdoors, often metering one shot and then waiting tens of seconds to several minutes per frame. May be using a film camera, a digital camera, or alternating between the two on the same outing. Carries an iPhone in portrait grip while shooting; rarely puts the phone down once a sequence is set up.

### 1.2 Film photographer with reciprocity correction (specialization)

The same photographer when shooting film stocks whose reciprocity behavior departs from the metered value. Needs the metered exposure to be corrected against the active film's published reciprocity data, not just a generic "stops" calculation. Different film stocks have different correction curves; some have only a manufacturer threshold, some publish a quantified formula (with optional manufacturer reference points), some publish only qualitative long-exposure guidance.

### 1.3 Multi-camera photographer (specialization)

The same photographer maintaining a personal camera list and selecting the cameras used in a shooting session — for example an analog medium-format body that needs reciprocity correction in parallel with a digital body that doesn't, or two film bodies loaded with different stocks that each need their own reciprocity profile. Common field combinations:

- **Digital plus film** — one digital body and one film body alternated shot-to-shot. Switching between them shall not force the photographer to rebuild the calculator (re-pick the film, re-enter base shutter, re-set ND) every time the active camera changes.
- **Two films, two bodies** — for example Portra 400 in one body and Acros II in another. Each camera needs its own selected film and its own reciprocity result preserved across switches.
- **Multiple simultaneous timers from different cameras** — one camera holding a long exposure while the photographer prepares the next shot on another. Each running timer carries enough identity for the photographer to tell at a glance which camera and which shot it belongs to.
- **Fast field switching** — composition changes are quick; the active-camera switch shall be a single, compact gesture rather than a settings detour, and shall not reset any inactive camera's setup.
- **Managed camera list** — the photographer can retain any number of cameras and select the subset used in the shooting pager. The camera list remains a shooting aid; equipment metadata and inventory-management features are out of scope (see §5).

Needs to identify *which* timer belongs to *which* shot at a glance, not memorize an unlabelled queue.

The product is **not** designed for the casual snapshot user, the studio strobe shooter, or the cinematography use case (those have very different metering loops and timer needs).

---

## 2. Core scenarios

Each scenario lists the user goal, the steps the app must support, and the boundary conditions where the app's behavior is non-obvious.

### Scenario 1 — Compute output shutter for an ND filter (digital workflow)

**Goal.** Photographer meters with the camera, then wants to know the shutter speed required after stopping down N stops with an ND filter.

**Steps.**
1. Set base shutter from the 1/3-stop densified ladder with camera-facing labels.
2. Build the Filter Stack from the Standard ND ladder, user-owned Filter Sets, or a mixture of both, using ND-only wheels and an optional mounted auxiliary summary as defined in `calculator/filter-sets.md`.
3. Read the output shutter on the result row.
4. (Optional) Start a timer from the output shutter when the value is long enough that an in-camera shutter or wristwatch is impractical.

**Boundary conditions.**
- The base shutter must come from the 1/3-stop densified ladder (55 values spanning 1/8000 .. 30 s) with conventional camera-facing labels. Free-text input is rejected.
- Standard supplies the whole-stop ladder `0, 1, 2, …, 30` and is always available. It is shown as a read-only, permanently selected Set-like entry while remaining a separate ND source. When no inventory has ever been saved, editable, initially unselected Sample Sets provide auxiliary examples, ND 3/6/10 stops, and extended ND100/ND200/ND400/ND100k examples. User-owned Filter Items may preserve validated decimal values and units; existing saved fractional Standard selections retain their contribution.
- Up to four ND wheels, or one auxiliary summary plus up to three ND wheels, can be used from Standard and Filter Set sources; the effective exposure loss is the sum of their active contributions and never exceeds 30 stops. Over-cap combinations are rejected or made unavailable rather than clamped after the fact.
- The output shutter is reported using conventional photographic notation. In the shipping 1/3-stop scale the calculated value is reported directly (formatted by the standard time-display rules) without snapping to a coarser ladder; the precise value drives any downstream timer.
- A future Settings preference may let a user request a coarser scale (Full / 1/2 stop). When such a preference exists, in-range full-stop results may snap to the conventional reference and long values above 30 s may present in a power-of-two doubling ladder (64, 128, 256 …). In the current release no such selector is exposed; all results follow the 1/3-stop reporting rule.

### Scenario 2 — Compute corrected exposure for a film stock (film workflow)

**Goal.** Photographer with a film camera meters the scene, then wants to know the *corrected* exposure that compensates for the film's reciprocity characteristic.

**Steps.**
1. Open the film picker (a dedicated modal surface, presented as a sheet in compact windows and a bounded modal in wide windows, not an in-screen dropdown).
2. Select a preset film stock from the launch catalog.
3. Read the film row's authority subtitle to confirm whether the active reciprocity profile is **Official guidance** (manufacturer-published) or **Unofficial practical** (community-derived). The label is always present for the authorities shipped in the launch dataset.
4. Set base shutter and ND as in Scenario 1.
5. The result section now shows two stable rows: **Adjusted Shutter** (ND-applied, pre-reciprocity) and **Corrected Exposure** (reciprocity-applied final value).
6. (Optional) Open the reciprocity details sheet to see the supporting data — reciprocity model (source + calculation), Graph, source reference (formula expression or published table anchors), app-derived comparison when applicable, and Sources sections, in that order, with a stable initial detent.

**Boundary conditions.**
- The Corrected Exposure row is *always visible* in film workflow — the layout shape does not change as the user pans through metered values that switch the result between *quantified*, *limited-guidance*, and *unsupported* outcomes.
- A *quantified* corrected exposure surfaces a numeric primary line plus a status badge. The status category is one of *No correction* (inside the source's no-correction threshold), *Formula-derived* / *Custom formula* or *Table-derived* / *Custom table* (on the active calculation curve — a guarded formula or a log-log table interpolation; the table or formula may be an official manufacturer source or a user-authored custom profile, with the same calculation basis either way), or *Beyond source range* / *Outside guidance* (a formula- or table-backed numeric continuation past the source's supported boundary; the badge carries a warning tone).
- A *limited-guidance* result surfaces calm explanatory text in place of a number. The app never fabricates a numeric corrected value when the data does not support one.
- An *unsupported* result with no numeric continuation surfaces a guidance note. The Start Timer button on the corrected row is disabled with an explanatory accessibility hint.
- The base shutter ladder, the ND ladder, and the result-reporting rules are identical to Scenario 1. Film selection does not change the calculator's exposure scale.

### Scenario 3 — Run a long-exposure timer

**Goal.** Photographer fires the shutter on the camera, then starts a timer in the app to measure the open-shutter duration.

**Steps.**
1. From the result section, the user activates a Start Timer affordance on the row whose value they want to time. In film workflow there are two start affordances — one on the Adjusted Shutter row, one on the Corrected Exposure row — and the user picks based on intent.
2. The timer appears on a *compact dock* that stays visible alongside the calculator on the shooting screen. The user can adjust ND or swap films for the next shot without dismissing the timer or losing sight of it.
3. The compact dock communicates, for each running timer: remaining time, *some sense of progress* over multiple time scales (so a 30 s timer and a 30 min timer both feel responsive), and a distinguishing identity cue independent of name and time text.
4. The user can open a *full-screen Timers workspace* from the compact dock — a separate destination that shows every running, paused, completed, and canceled timer together for full management. Its exact placement/entry gesture is a design decision, not a requirement.
5. When the timer's duration elapses, the system surfaces a completion signal that reaches the user even if they are not looking at the phone (camera in hand, phone in pocket), and the timer's card transitions to a "Done" state in-app.

**Boundary conditions.**
- Each timer has a stable identity. Ordering: active group with most recent first, terminal group (completed and canceled together) with most recent terminal time first.
- A timer's duration is rejected at start time if it is not strictly positive *and* finite — `Inf` and `NaN` are forbidden.
- A timer carries an auto-generated name and a basis-summary line so the user can reconstruct *which shot* the timer belongs to. The name reflects the start source (digital result vs. film adjusted vs. film corrected) and includes the film stock name when relevant.

### Scenario 4 — Pause and resume

**Goal.** Photographer wants to pause a running timer (e.g. clouds change, the subject moves) and resume it later from the same logical point.

**Steps.**
1. Tap the running timer's pause affordance.
2. The timer enters paused state. Wall-clock time may pass; the paused timer does not auto-complete.
3. If the timer has not been canceled, tap resume; the timer continues from the *frozen remaining time* at the moment of pause, not from the original end date.

**Boundary conditions.**
- A pause whose remaining time has already reached zero short-circuits to *completed* rather than entering a zero-remaining paused state. The user never sees a "paused at 0 s" timer.
- A paused timer's hypothetical completion time is observable for display purposes, but resume always recomputes the end date as *now + remaining time*. The original end date is not preserved across pause.

### Scenario 5 — Run multiple timers in parallel

**Goal.** Photographer running two or more cameras (or two pending exposures from the same camera) keeps a separate timer per shot.

**Steps.**
1. Repeat Scenario 3 to start a second timer. The compact dock accommodates additional timers without losing the calculator above; each timer carries a unique identity cue so the user can pick a card at a glance without reading text.
2. The user can focus a single timer to inspect it more closely.
3. The user can pause one timer while the others continue running.
4. Completed and canceled timers gather together in the terminal group, most recent terminal time first.

**Boundary conditions.**
- A timer's identity cue is *stable for the timer's lifetime* — it does not shift when the user reorders, focuses, or moves a timer between the active group and the terminal (completed/canceled) group.
- The compact dock and the full-screen Timers workspace each present timer cards from the same underlying collection; opening or closing the full-screen workspace does not recompute the compact dock's cards.
- The lock-screen surface (Scenario 6) shows *one* representative timer at a time, even when multiple timers are running. Selection rule lives in Scenario 6.

### Scenario 6 — Lock-screen monitoring

**Goal.** Photographer puts the phone down (or in a pocket) while the shutter is open and uses the device's lock-screen surface to glance at remaining time without unlocking.

**Steps.**
1. Start a timer (Scenario 3).
2. Lock the phone. A lock-screen surface communicates the *representative* timer's name, duration, and end date.
3. The lock-screen surface updates frequently enough that the user perceives time advancing without unlocking.
4. Once no running or paused timer remains (each has completed, been canceled, or been removed), the lock-screen surface goes away.

**Boundary conditions.**
- The representative is the active timer with the earliest end date. Ties resolve deterministically — the user shall never see the surface flicker between two timers because the implementation broke a tie inconsistently.
- Continuity through app-active / background transitions: the surface shall not flicker between two representatives during a scene-phase change unless the underlying selection actually shifted.
- The lock-screen surface shall never display a timer that no longer exists — once every running/paused timer has stopped, the surface ends.

### Scenario 7 — App restart with timers in flight

**Goal.** Photographer's phone restarts (battery, manual force-quit, OS update) while one or more timers are running or paused. On reopen the timers are still there.

**Steps.**
1. With timers running and paused in the workspace, force-quit the app or restart the phone.
2. Reopen the app. The previously running timers are restored — running timers reflect wall-clock progress while the app was dead, paused timers retain their frozen remaining time unless they meet the automatic cancellation conditions.
3. A running timer whose end date has already passed restores as completed; the completion timestamp is the original end date, not the restoration moment.

**Boundary conditions.**
- Persisted timer state shall evolve only via backward-compatible additions: a snapshot written by an older release must continue to restore correctly under the current release.
- A persisted paused timer whose freeze metadata is missing or inconsistent is treated as corrupted input. The system surfaces such an entry as completed rather than fabricating a plausible-looking timestamp; the user never sees a paused timer with a "paused-at" time that did not actually happen.
- A timer whose duration is non-finite never enters persistence — the input guard at start time rejects it before any state is written.

### Scenario 8 — Restart with a film selection in flight

**Goal.** Photographer's selected film stock and the calculator's working context survive app restart so they don't have to re-pick them after every interruption.

**Steps.**
1. Select a film, set base shutter, and build the Filter Stack.
2. Force-quit the app.
3. Reopen. The same film, base shutter, Filter Stack, and last-used Filter Source are restored.

**Boundary conditions.**
- A persisted film id that no longer exists in the catalog drops the selection silently and writes a clean snapshot back so subsequent reads are not confused.
- Base shutter and Standard filter rows are sanitized on restore against the active exposure scale's ladders. Filter Set references and contributions are validated against the Filter Set contract; unresolved or invalid state is skipped safely rather than fabricated.
- A persisted Filter Stack restores its wheels, source identity, physical-item references, and calculation modes while preserving the 30-stop cap. A legacy Standard-only stack retains its existing whole-stack validation and fallback behavior.
- A snapshot written by an older release that predates the exposure scale token, fractional ND, the ND stack, or Filter Sets shall continue to restore correctly: missing fields resolve to shipping defaults, and a legacy whole-stop value restores as a single Standard wheel.

### Scenario 9 — Use owned filters in a shooting Filter Stack

**Goal.** A photographer wants the calculator to mirror the physical filters they carry and mount, including combinations drawn from more than one holder or Filter Set.

**Steps.**
1. Start with Add Filter. Register the physical Filter Item and choose its Filter Set in the same editor; when no writable Set exists, New Filter proposes an editable New Filter Set and creates it together with the item only on successful Save. If the desired Set does not exist, create it from that field and return to the in-progress filter with its destination field set to the new Set.
2. In Shooting Filters, keep Filter Sets visible and select more than one for the active camera when needed. Changing the selected sets immediately changes the auxiliary list to the union of their Color, Effect, CPL, and GND items. Selecting a Filter Set alone mounts nothing.
3. Select one or more auxiliary filters, including items from different selected Filter Sets, choose CPL loss or GND Record only / Apply to exposure as needed, and Apply. Main shows their identities and contributions in one space between Base Shutter and ND.
4. Adjust and add ND only on Main. Use Standard or selected Filter Set ND sources through the existing ND wheels and Plus. Use up to four ND wheels without auxiliary items, or up to three with them.
5. Edit Filter Sets from their always-visible Shooting Filters rows or add a Filter Set from the final Add Filter Set row. Removing a Set from this camera is distinct from globally deleting it from inventory.
6. Switch cameras and return later without rebuilding either camera's selected Filter Sets, ND wheels, auxiliary selections, or last successfully added ND source. Digital and film users can both stay with Standard only; film selection remains independent.

**Boundary conditions.**
- Standard and multiple Filter Sets may coexist in one stack. ND wheels from the same source remain together, and ND source groups are ordered by their ND subtotal from greatest to least; equal subtotals place Standard first and then follow the user-defined Filter Set order.
- One physical Filter Item cannot be selected twice on the same camera. Two equal physical filters remain selectable when they were registered as separate items.
- Empty means that no physical filter is mounted. Record only means that an identified physical filter is mounted but contributes zero stops; the two states are not interchangeable.
- CPL exposure-loss choices are user-editable decimal values because loss varies by product and use. GND calculation is either zero or its complete registered value; partial-frame estimation is not required.
- The active contribution sum never exceeds 30 stops. A rejected change leaves the previous valid state intact.
- Filter Set names and colors organize the inventory but do not determine calculation or identity, and color is never the only identifying cue.
- Registered-value notation memory is limited to one open Filter Set editing session. Only a successfully saved new Fixed or GND item updates it; editing an existing item, saving a CPL, canceling, or a failed save does not. The memory does not cause a new item's behavior kind to inherit from the previous item.
- An assistive-technology adjustment shall not become trapped on an unavailable adjacent filter. It skips unavailable candidates in the requested direction and selects the next available candidate; if none exists before the end of the wheel, the current selection remains and the reason is announced.
- While the platform screen reader or touch-exploration mode is active, changing a filter value shall not automatically move any wheel. The current wheel order remains stable for spatial memory and focus continuity. When that mode is turned off, the system resumes its normal value-based order after the current interaction settles.
- Plus source browsing creates no intermediate wheels. A changed final source adds exactly once only after final snap and the commit barrier; returning to the starting source adds nothing, and a rejected add preserves the stack, total, and remembered source.

---

### Scenario 10 — Continue shooting as the available screen changes

**Goal.** Use the same shooting and timer workflow on a phone, tablet, or
foldable, including a short outer display and a larger unfolded display,
without losing access to controls or the current task.

1. Prepare a shot and start a timer.
2. Rotate the device, fold or unfold it, or resize the app window.
3. Continue adjusting the next shot, using selection and editing surfaces,
   and monitoring or managing timers in the available space.

**Boundary conditions.**

- A larger device can still provide a narrow or short app window.
- Keyboard, system UI, large text, and display-reserved regions reduce
  the room available to content.
- Changing the window must not discard edits, switch the selected camera,
  reset shooting settings, or interrupt or duplicate a timer.

### Scenario 11 — Preserve and revisit shooting records

**Goal.** Keep selected finished exposures together so the photographer can
review the captured records after leaving and reopening the app.

1. Finish or cancel one or more timers and select their History events.
2. Preserve the selection in a Shooting Collection.
3. Open the Collection and inspect individual records, including after an
   app restart or removal of the original History entries.

**Boundary conditions.**

- Older events may have less captured information; current shooting settings
  must not be used to invent that missing context.
- Ordinary timer work continues independently of record preservation.
- Related records can be suggested together, but remain under the
  photographer's explicit selection control before preservation.

## 3. Functional requirements

Each requirement is a "system shall" obligation with a back-reference to the originating scenario. The wording is intentionally close to acceptance-criteria style.

### 3.1 Calculator

- **FR-1.1** The user shall enter base shutter values only from the shipping 1/3-stop densified ladder with conventional camera-facing labels (sub-1 s as `1/N` reciprocal fractions, ≥ 1 s as integer or `N.Ns` per camera convention). Free-form numeric entry is not accepted. (Scenario 1, 2)
- **FR-1.2** Standard ND choices shall use whole stops `0, 1, 2, …, 30` in every notation. Registered Filter Items support validated decimal values; removal of old Standard options shall preserve existing saved contributions. (Scenario 1)
- **FR-1.2a** The user shall be able to use up to four ND-only wheels, or a mounted auxiliary summary plus up to three ND-only wheels, selected from the shipping Standard ND ladder, user-owned Filter Sets, or both. The system shall compute with the active contributions' sum as the effective filter value, keep that sum within 30 stops, and reject rather than clamp an over-cap selection. Reordering shall retain each wheel's identity and shall not change the sum. (Scenario 1, 9)
- **FR-1.3** The system shall compute the output shutter from base shutter and ND using exposure-stop arithmetic. (Scenario 1)
- **FR-1.4** The system shall present the output shutter using conventional photographic notation. In the shipping 1/3-stop scale the calculated value is reported directly, formatted by the standard time-display rules, without snapping back to a coarser ladder. The exact value is preserved for downstream timer use. A future Settings preference may enable snapping to a full-stop ladder (and the power-of-two ladder above 30 s) when the user opts into a coarser scale; until then no such snap is applied. (Scenario 1)
- **FR-1.5** The system shall reject calculation inputs that produce non-finite results (overflow / NaN) by surfacing a typed failure to the caller rather than a number that could mislead. (Scenario 1 boundary)
- **FR-1.6** While the user is dragging an input value, the system shall preview the resulting output without committing to the input until the gesture ends. The user can release on the original value to revert. (Scenario 1)

- **FR-1.7** The user shall be able to start registering a physical Filter Item without first creating a Filter Set. New Filter exposes writable Set selection and inline creation; with no writable Set it proposes an editable New Filter Set created with the item only upon successful Save. Cancel creates neither. Standard is never a physical-item destination. User and Sample Sets remain editable/deletable; registration alone neither mounts an item nor selects its Set for a camera. (Scenario 9)
- **FR-1.8** The user shall be able to combine Standard values and registered physical Filter Items in one stack while the system prevents the same physical item from appearing twice on one camera. (Scenario 9)
- **FR-1.9** The system shall distinguish an empty wheel from a mounted record-only filter and shall preserve the mounted item, its chosen contribution, and its original registered representation in captured shot context. (Scenario 9)
- **FR-1.10** The user shall be able to choose from configured CPL exposure-loss choices and to record a GND with either zero or its full registered contribution for the current shot. (Scenario 9)
- **FR-1.11** Each camera shall preserve its multiple selected Filter Sets, ND wheels, mounted auxiliary selections, and last successfully added ND Filter Source independently across camera switches and app restarts. Set availability shall not imply physical compatibility. Standard remains always available outside user-Set selection. (Scenario 9)
- **FR-1.12** Within one open Filter Set editing session, successfully saving a newly created Fixed or GND item shall make its selected registered-value notation (Stops, OD, or ND) the initial notation for the next new item. Editing an existing item, saving a CPL, canceling, or a failed save shall not change this memory. Closing the editor or restarting the app shall reset the initial notation to Stops, and every new item shall still initialize its behavior kind to Fixed independently of the remembered notation. (Scenario 9)
- **FR-1.13** For an ND source, Plus shall add with one direct gesture: a tap adds its currently displayed source exactly once; a drag or fling that settles on a different source adds that final source exactly once after final snap and the commit barrier. Intermediate candidates and a return to the starting source shall add nothing. Plus shall not expose a management long-press route. A rejected add shall preserve the stack, total, and remembered source. Selecting the Shooting Filters action opens camera Filter Set and auxiliary selection without adding a wheel or changing ND-source memory. (Scenario 9)
- **FR-1.14** When assistive technology adjusts a Filter Set wheel, an unavailable adjacent candidate shall not block movement toward later available candidates. The system shall skip unavailable candidates in the requested direction and select the first available candidate; if none exists before that end of the wheel, it shall preserve the current selection and announce the reason. (Scenario 9)
- **FR-1.15** Each filter wheel shall expose a concise stable identity separately from its current selection to assistive technology. A successful adjustment shall interrupt any ongoing focus description and announce the newly committed selection without repeating the wheel identity, usage guidance, or Total; after rapid consecutive adjustments, the final committed selection shall be announced while the complete Total remains separately reachable through the status region. A rejected adjustment shall preserve the selection and announce only the actual unavailability or boundary reason. Plus shall expose Add and source selection on its focusable control; auxiliary selection remains reachable from Main. Automatic cleanup need not expose a separate Remove action, but an actual empty-wheel removal shall be announced once while a screen reader is active. (Scenario 9)
- **FR-1.16** While a platform screen reader or touch-exploration mode is active, automatic value-based Filter Stack reordering shall be suspended so wheel positions and accessibility focus remain stable. Turning that mode off shall resume the normal ordering once after the current interaction and commit settle, without changing wheel identity, selection, or total. (Scenario 9)
- **FR-1.17** Standard-only digital and film use shall require no custom inventory. Advanced users shall select reusable candidate Filter Sets per camera without automatic mounting or inferred physical compatibility. (Scenario 9)
- **FR-1.18** Mounted auxiliary filters shall use one summary space between Base Shutter and ND, hidden entirely when none are mounted. The summary shall expose individual identities and current contributions; Total shall be prominent within the existing one-row status region. Detailed selection and inventory editing shall use separate popup/setup surfaces. (Scenario 9)
- **FR-1.19** Color filters shall record optical color separately from source color and loss; Color and Effect filters shall be available on both digital and film cameras with explicitly supplied contributions. (Scenario 9)
- **FR-1.20** Shooting Filters shall not duplicate ND selection. ND wheels and ND-wheel creation remain on Main. Shooting Filters shall use a dense shooting-oriented layout with a fixed-height Selected filters panel showing selected count, auxiliary exposure reduction, and a vertically scrollable list of every selected auxiliary item. No selected item may be hidden behind a +N-more summary. Each selected row preserves the user-defined name, type, and current contribution or mode; the name alone may ellipsize. Below it, each Selected Set uses one compact header and, when it contains auxiliary items, one indented, free-scrolling horizontal strip whose ordinary controls are equal width and show at least three complete items at once on the default-size iPhone surface. Selecting a filter shall not change the Set's vertical footprint. Compact Available Sets and no persistent explanatory footer remain. (Scenario 9)
- **FR-1.21** Shooting Filters shall support selecting multiple auxiliary Filter Items at the same time, including items from different selected Filter Sets. Selected Sets use one-line headers with leading remove, name-to-edit, and contextual filter creation. Each Filter Item control shows the user-defined name and item type separately, permits at most two lines for the name, and uses a non-color selected cue. The strip scrolls freely without snap/recentering and preserves position through selection/choice changes. A selected CPL or GND exposes a distinct compact secondary choice affordance so changing the choice does not require unmounting the item. GND modes are presented by effect: Record only = 0-stop contribution; Apply to exposure = full registered contribution, with no additional confirmation popup. An empty Set uses a compact full-width Add Filter row. Available Sets are alphabetically sorted compact rows with name-to-edit plus trailing add-to-selected. Standard is displayed first, followed by selected user Filter Sets ND-only, mixed ND and auxiliary, auxiliary-only, then empty, preserving working selection/addition order within each group. Manual Filter Set and Filter Item reordering is not provided; items use ND, Color, Effect, CPL, GND order and alphabetical order within kind. (Scenario 9)
- **FR-1.22** Shooting Filters shall treat camera Filter Set selection and auxiliary mounting as one working session. Removing a Selected Set moves it to Available Sets and hides its auxiliary rows without immediately changing committed camera state; adding it again in the same session restores its retained auxiliary working selections. Apply commits the working Set selection and auxiliary selection together, removing camera-only auxiliary and ND references from Sets that remain unselected, with no additional Apply-time confirmation. Cancel or dismissal discards session selection changes while preserving explicit inventory edits and their required camera-reference reconciliation. A fresh/new camera has Standard available and shown selected, with user and Sample Sets unselected and no auxiliary items mounted. Inventory edits remain immediate and are not rolled back. (Scenario 9)
- **FR-1.23** Every user-created Filter Set editor shall provide a destructive Delete Filter Set action with confirmation that names the Set and makes clear that the Set, its Filter Items, and camera references are removed globally. Standard shall be read-only and non-removable; existing former Default Sets become ordinary user Sets with identities and references preserved. Cancel or dismissal shall preserve inventory and camera state. Filter Set creation, selection, editing, and deletion shall remain reachable without a separate Manage Filter Sets destination or hidden Plus-management route. Existing Filter Items shall have an enabled Filter Set field so they may be moved between Sets while preserving stable identity. Saving a move is an immediate inventory edit independent of Shooting Filters Apply/Cancel. An auxiliary selection moved to an unselected destination Set becomes unchecked rather than selecting that Set automatically; movement between selected Sets preserves a valid selection. (Scenario 9)


### 3.2 Reciprocity

- **FR-2.1** The system shall present a curated set of preset films at launch, each with exactly one primary reciprocity profile. The launch catalog shall be sourced primarily from current official manufacturer documentation and shall cover quantified profiles — guarded-formula profiles and official table log-log profiles (both with optional manufacturer source-evidence rows) — and limited-guidance profiles whose long-exposure section is qualitative only. A film whose only usable quantified guidance is a verified third-party publication may ship with an honestly-labeled unofficial-authority primary profile instead (see reciprocity/catalog.md); this class exists in the current release. It shall preserve published guidance — threshold ranges, table anchors, color-filter recommendations, development-time hints, and stop-signal boundaries — in a form the user can drill into. (Scenario 2)
- **FR-2.2** Given a metered exposure and an active profile, the system shall classify the result into exactly one of three forms — *quantified*, *limited-guidance*, or *unsupported* — and shall not allow a result that represents more than one form at once. (Scenario 2)
- **FR-2.3** A *quantified* result shall carry a corrected exposure value, a status badge the user can read at a glance, and provenance the user can drill into to see the source and calculation method — the formula expression where the model is a formula, or the published table anchors where the model is the official log-log table — plus any manufacturer reference points. (Scenario 2)
- **FR-2.4** A *limited-guidance* result shall present calm guidance text instead of a corrected number. The system shall not fabricate a numeric corrected value when the underlying data does not support one. (Scenario 2 boundary)
- **FR-2.5** An *unsupported* result with no numeric continuation shall present a guidance note and shall disable the Start Timer affordance on the corrected-exposure row, with an accessibility hint explaining why. An *unsupported* result that carries a numeric continuation outside the supported range (a formula prediction or a table-derived extrapolation past the source-range boundary) shall surface the value with a warning-toned badge and shall keep the Start Timer affordance enabled. (Scenario 2 boundary)
- **FR-2.6** Reciprocity evaluation shall be deterministic — the same profile and metered value shall always produce the same result form, corrected value, and status indication. (NFR-D.1)
- **FR-2.7** The user shall reach the film selection through a dedicated, dismissible surface rather than an inline dropdown that competes with the calculator for screen room. (Scenario 2)
- **FR-2.8** Reciprocity coverage shall not be limited to films with a quantified formula. Threshold-only and limited-guidance published guidance are first-class scope rather than lesser fallbacks. Honestly-labeled unofficial-authority preset entries (FR-2.1) and user-defined custom entries (FR-2.9, FR-2.15) are current, first-class scope alongside official manufacturer-sourced profiles — neither is reserved future capacity. (Scenario 2 boundary; complements FR-2.2)
- **FR-2.9** The user shall be able to author a **custom reciprocity formula profile** through a formula-first editor that exposes the four formula terms (corrected exposure at the anchor, metered exposure at the anchor, curve exponent, fixed offset) and the two range/policy boundaries (the no-correction upper bound and the source / confidence upper bound). A custom profile shall use the same shared guarded formula evaluation path as a preset formula profile. (Persona 1.2)
- **FR-2.10** The user shall be able to **save, reuse, select, edit, and delete** custom reciprocity profiles. A saved custom profile shall survive an app restart and shall be selectable from the same film picker as the preset catalog, presented in its own group so it cannot be mistaken for a manufacturer-published entry. (Persona 1.2; Scenario 2)
- **FR-2.11** A custom profile selected on the calculator shall drive the Corrected Exposure on the same terms as a preset profile, and the **Start Timer** affordance on the Corrected Exposure row shall be available whenever the custom-profile result is quantified or carries a numeric formula continuation past the source range. (Persona 1.2; Scenarios 2, 3; extends FR-2.5)
- **FR-2.12** The editor shall **reject or safely present** invalid formula input — for example a non-positive anchor exposure, a missing exponent, or range boundaries in the wrong order — by surfacing an inline explanation of the violated constraint and suppressing preview output that would suggest the invalid state produces a usable correction. The system shall never persist a custom profile whose formula state violates the shared parameter contract. (Persona 1.2)
- **FR-2.13** A custom profile's **photographer-supplied source metadata** (source kind, manufacturer / stock label, reference URL) shall be preserved verbatim and shall **never be presented as manufacturer authority**. The film row authority subtitle, the picker row badge, the Details surface, and any timer launched from a custom profile shall make clear that the result came from a user-defined profile. (Persona 1.2; complements FR-2.3)
- **FR-2.14** Each timer started from a custom-profile calculation shall preserve enough custom-profile identity in its metadata for the photographer to recognise that the timer's duration came from a user-defined profile, even after the source custom profile is later edited or deleted. (Scenarios 3, 5; extends FR-4.6)
- **FR-2.15** The user shall be able to author a **custom reciprocity table profile** by entering metered→corrected duration anchor rows; the table shall calculate through the same log-log interpolation model a preset table profile uses. A custom table profile shall support the same save/reuse/select/edit/delete lifecycle as a custom formula profile (extends FR-2.10). (Persona 1.2)
- **FR-2.16** From a saved custom table, the system shall derive a fitted-formula preview for inspection only — it is never itself an active shooting calculation. The preview shall include fit/error information; a fit that would shorten exposure anywhere in range shall present as unusable with no adoption path, and a merely poor fit shall carry a warning without blocking inspection. (Persona 1.2)
- **FR-2.17** The user shall be able to create a new, independent **custom Formula** profile seeded from a saved table's fitted preview ("Create Formula from table"). Cancel shall create nothing; Save shall create a separate profile whose calculation parameters remain independent of the source table afterward — editing or deleting either one shall not mutate the other. (Persona 1.2; extends FR-2.9, FR-2.10)
- **FR-2.18** A preset film may expose more than one selectable reciprocity profile — a primary plus an alternate/derived model (for example an app-derived formula alongside an official table). When a film offers more than one, the user shall be able to select among them, and the selection shall persist per camera across an app restart (extends FR-8.2, FR-5.2). (Persona 1.2, 1.3; Scenario 2)

- **FR-2.19** Preset and Custom films shall retain independent Positive/Negative and Color/Black & White classifications. Photographers shall be able to choose both when creating or editing Custom films and reuse the saved values after restart. Existing valid Custom data shall restore with compatible defaults, while Presets shall use source-verified classifications. Film classification shall preserve existing exposure, reciprocity, camera-selection, and captured-timer behavior. (Persona 1.2; Scenarios 2, 8)

- **FR-2.20** Photographers shall be able to verify the selected film's color classification and polarity in Reciprocity Details. Main shall briefly identify the current film's classifications after film selection, app launch/resumption, return to shooting, and camera switching, while preserving the shooting layout and calculation state. (Persona 1.2, 1.3; Scenarios 2, 8)

### 3.3 Timer lifecycle

- **FR-3.1** The system shall start a timer only with a duration that is strictly positive and finite. Infinite, NaN, or non-positive durations are rejected at the entry point, before any persisted state is written. (Scenario 3 boundary)
- **FR-3.2** A timer shall move only along these state transitions: *running → paused*, *paused → running*, *running → completed*, *running → canceled*, and *paused → canceled*. *Paused → completed* is not a direct transition — a paused timer must resume before it can complete; a pause attempted with zero remaining time short-circuits directly to completed instead of entering paused (FR-3.5). Other transitions are not representable; *completed* and *canceled* are both terminal and distinct from each other — a canceled timer never becomes completed. (Scenario 3, 4)
- **FR-3.3** A paused timer shall not consume wall-clock time toward its completion. The frozen remaining time is preserved as the user left it. (Scenario 4)
- **FR-3.4** Resume of a timer that has not been canceled shall restart the timer from *now + frozen remaining time*; the original end date is not preserved across pause. (Scenario 4 boundary)
- **FR-3.5** A pause whose remaining time has already reached zero shall short-circuit to completed rather than enter a zero-remaining paused state. (Scenario 4 boundary)
- **FR-3.6** Each transition into completed shall produce exactly one external completion signal to the user. Pending signals shall be cancelled when a timer is removed or transitions running → paused. (Scenario 3)
- **FR-3.7** Active timers shall be presented most-recent-first; completed and canceled timers together form one terminal group, presented most-recently-terminated-first; ties shall resolve deterministically so the user does not see an unstable order. (Scenario 5)

- **FR-3.8** Paused timers shall be canceled when a new timer starts successfully or after two minutes paused, including during app downtime. The user shall be told they were canceled, and History shall preserve the records and remaining exposure time. Other running timers remain unaffected. (Scenarios 4, 7)
- **FR-3.9** While a timer is paused, the photographer shall see the time left to resume and understand that it will be canceled afterward. This fixed two-minute window has no customization setting. (Scenario 4)

### 3.4 Multi-timer + lock-screen

- **FR-4.1** The system shall support multiple concurrent timers, each with a stable identity that survives running, paused, completed, canceled, reordered, focused, and inspected transitions. (Scenario 5)
- **FR-4.2** Each timer shall carry a non-text identity cue (e.g. a tint, shape, or pattern) that distinguishes it from sibling timers at a glance, without depending on the user reading name or time text. The cue shall be stable for the timer's lifetime. (Scenario 5)
- **FR-4.3** The lock-screen surface shall show at most one timer at a time. The selection rule (earliest end date, deterministic tiebreak) is documented in Scenario 6. (Scenario 6)
- **FR-4.4** When no running or paused timer remains, the lock-screen surface shall end. The user shall never see a lock-screen timer that no longer exists. (Scenario 6)
- **FR-4.5** The lock-screen surface shall update frequently enough that the user perceives time advancing without unlocking the phone. (Scenario 6)
- **FR-4.6** Each timer shall carry enough identity metadata — at minimum the managed camera identity and captured display name it was started from, its film selection (if any), and the exposure-source kind that produced it — to let the user associate it with the intended camera, shot, and exposure. Identity metadata is captured at start time, is not resolved against the current camera list, and shall not drift across the timer's lifetime even when the active camera, camera name, or active film selection later changes. (Scenario 5; Persona 1.3)
- **FR-4.7** A timer started without a calculator-bound source — the *manual* path, used when an external precomputed shutter is supplied — shall not inherit camera, film, or exposure-source identity from whatever is active at start time. The presentation layer falls back to a generic basis label rather than borrowing the active camera's identity. (Scenario 5; Persona 1.3)

### 3.5 Persistence

- **FR-5.1** Timer state (running / paused / completed / canceled information needed for the state machine) and timer presentation metadata (the name, the basis-summary line, and the LIFO insertion order the user sees) shall both survive an app restart. (Scenario 7)
- **FR-5.2** Each managed camera's calculator context — selected film, exposure scale token, base shutter, the ND filter stack (FR-1.2a; restored wholesale, with an invalid persisted stack rejected as a whole back to the legacy single ND value, never clamped), and Target Shutter duration when set (FR-9.1, FR-9.5) — shall survive an app restart so the user does not redo the picker on every interruption. The exposure scale token is recorded so a future Settings preference can carry the user's prior choice across an upgrade rather than overwriting it. (Scenario 8)
- **FR-5.3** Persisted shapes shall evolve only via backward-compatible additions. A snapshot whose shape is named by the applicable migration contract must continue to restore correctly under the current release; in particular, supported status tokens from older releases must continue to be accepted on read. (Scenario 7)
- **FR-5.4** A running timer whose end date has already passed during the app's downtime shall restore as completed, with the original end date as the completion timestamp — not the moment of restoration. (Scenario 7 boundary)
- **FR-5.5** A persisted paused timer whose freeze metadata is missing or inconsistent shall be treated as corrupted input. The system shall surface such an entry as completed rather than fabricating a plausible-looking timestamp. (Scenario 7 boundary)
- **FR-5.6** On restore, a film selection whose id is no longer present in the catalog shall be dropped silently. The system shall write a clean snapshot back so subsequent reads are not confused. (Scenario 8 boundary)

### 3.6 Calculator screen and workspace

- **FR-6.1** Calculation and a compact, glanceable timer presence shall live together on a single primary shooting screen: the user monitors a running exposure's remaining time without navigating away from the calculator. Full timer management (inspecting and acting on every timer at once) is a separate full-screen destination, deliberately reached from that compact presence rather than folded into the shooting screen. (Scenario 3, 5)
- **FR-6.2** The app's surfaces shall adapt to available width and height so the user can reach all functions on phones, tablets, and foldables. Related content may be rearranged while preserving the same shooting workflow and information hierarchy. At device-default font size, ordinary shooting on supported windows shall not require vertical scrolling of the main shooting content. A smaller window shall not automatically qualify for a scrolling exception; its supported status and any exception require an explicit product decision. (Scenario 1, 10)
- **FR-6.3** The compact dock and the full-screen Timers workspace shall each show every running, paused, completed, and canceled timer from the same underlying collection — the compact dock through a visible summary and access to remaining timers on the shooting screen, the full-screen workspace with full per-timer management actions. Intermediate states between the two are out of scope. (Scenario 3, 5)
- **FR-6.4** The compact dock shall coexist with the calculator without obscuring it; the user can adjust calculator inputs while a timer runs without dismissing the compact timer summary. The summary may move between a bottom strip and a side rail as the available space changes. (Scenario 3, 5; placement is a design choice, not a requirement.)
- **FR-6.5** The reciprocity details surface shall present its sections in a fixed order — *reciprocity model (source + calculation)* first, then *Graph*, then *source reference data* (formula expression or published table anchors; source-only) with an *app-derived comparison* when the active model is explicitly app-derived, then *Sources*. The order keeps the active model and its curve first, with the published source data and citations following. (Scenario 2)

### 3.7 Orientation and inputs

- **FR-7.1** On phones and folded outer displays, the app shall retain portrait orientation where the operating system permits it. On tablets, unfolded displays, and windows whose shape or orientation is controlled by the operating system, the photographer shall be able to continue working in the available space without relying on a portrait lock. (Persona 1.1; Scenario 10)
- **FR-7.2** Base shutter and ND shall be entered through controls that snap to valid values. Free-text numeric input is not accepted, so a typo cannot put the calculator into an unphotographic state. (Scenario 1)
- **FR-7.3** Changing the available screen shall preserve the user's camera selection, shooting settings, uncommitted input, and current task without interrupting or duplicating timers. System UI and display-reserved regions shall not make required content or actions inaccessible. (Scenario 10)

### 3.8 Managed camera list

- **FR-8.1** The system shall provide a user-managed camera list with no numerical product limit. A photographer may retain cameras and choose the subset shown in the shooting pager. (Persona 1.3)
- **FR-8.2** Each managed camera shall preserve its own calculator state — selected film and active reciprocity profile, base shutter, ND, exposure scale, the most recently derived reciprocity result, and Target Shutter state (FR-9.1). Digital-vs-film workflow is derived entirely from whether the camera has a selected film, not an independently stored field. A calculator change on the active camera shall not propagate to another camera. (Persona 1.3; Scenario 1, 2)
- **FR-8.3** Switching the active pager camera shall preserve every other camera's calculator state untouched. The transition shall not invoke a reset path on the calculator, film selection, or reciprocity result. (Persona 1.3)
- **FR-8.4** The user shall be able to change the active camera from the main shooting workspace through a single, glanceable pager affordance. After the last displayed camera, the pager shall provide a non-camera utility page with direct camera-management and camera-creation actions; the all-hidden state shall provide the same actions. Visiting these routes shall not change the active camera or disrupt active timers. The Settings route to camera management remains available. (Persona 1.3)
- **FR-8.5** Each managed camera shall have a stable identity independent of its display name. Existing identities `camera1` through `camera4` shall be preserved verbatim on migration, and no identity — including one belonging to a deleted camera — shall be assigned to a different camera. (Persona 1.3; complements FR-4.6)
- **FR-8.6** The managed list, its global order, pager inclusion, active camera, names, and each camera's calculator state shall survive an app restart. The next automatic-name number shall survive independently in dedicated persistent state and shall never be reconstructed from current cameras or names. This release supports the fixed-slot storage shape represented by the official 0.8.0 platform fixtures defined in `docs/verification/Strategy.md`: migration preserves identities, names, calculator state, order, pager inclusion, and active camera, and initializes the next automatic name as `Camera 5`. If no stored next number can be read, the next camera addition uses the normal automatic-allocation flow starting at 5. Each later official managed-camera release shall add a migration path that preserves the exact sequence value. (Persona 1.3; Scenario 8)
- **FR-8.7** The user shall be able to add, rename, hide, show, delete, and reorder cameras from camera management. Camera names are trimmed and blank submitted names are rejected without changing the stored name. User-entered names may duplicate current or historical names. Automatically generated `Camera N` names use a persisted sequence that starts at 5 after the initial four cameras and never reuses a number after rename, hide, or deletion. When the sequence cannot be read, normal allocation restarts at 5 and may repeat a display name without reusing camera identity. Each generated name is localized when created and then preserved as stored text. Deletion requires confirmation; edit mode supports reordering and selected-camera hide/delete actions. (Persona 1.3)
- **FR-8.8** Hiding, deleting, renaming, or reordering a camera shall not alter any timer's captured identity or name, and shall not interrupt a running timer. Reusing a current or historical display name shall not reconnect, inherit, or merge camera state or timer history. (Persona 1.3 boundary; complements FR-4.6)
- **FR-8.9** Camera management shall use the same visible interaction hierarchy, row information, action labels, swipe-to-delete behavior, drag-reorder behavior, normal/edit bottom actions, and post-action accessibility announcement on iOS and Android. iOS shall also move VoiceOver focus to the resulting camera or empty state; Android shall retain the current TalkBack focus. Platform-native modal containers, typography, spacing, selection indicators, confirmation presentation, and equivalent icon artwork may differ. (Persona 1.3)
- **FR-8.10** Within camera management the visual emphasis shall favor orientation and management over creation: `Close`, `Edit`, and `Done` remain clearly visible controls, `Add camera` uses secondary emphasis rather than a solid accent fill, and every `Add camera` action carries a leading plus glyph on iOS and Android. (Persona 1.3)

### 3.9 Target Shutter

- **FR-9.1** The app shall support an optional Target Shutter workflow for comparing a desired final exposure duration against the current calculated result. (Persona 1.1; Scenarios 1, 2)
- **FR-9.2** In non-film workflow the comparison value shall be the Adjusted Shutter; in film workflow with a quantified corrected exposure the comparison value shall be the Corrected Exposure. In film states where no quantified corrected exposure exists, the system shall not present a fabricated comparison. (Scenarios 1, 2; complements FR-2.4)
- **FR-9.3** The target duration shall remain fixed while base shutter, ND, film selection, or reciprocity policy results change; only the comparison value updates. Editing the target is the only way to mutate it. (Scenarios 1, 2)
- **FR-9.4** The user shall be able to start a timer from the Target Shutter. A timer started this way shall use the target duration itself as its duration and shall carry a distinct exposure-source identity that keeps it distinguishable from Adjusted Shutter and Corrected Exposure timers across the timer's lifetime (extends FR-4.6). (Scenarios 3, 5)
- **FR-9.5** Target Shutter state shall be scoped per managed camera (extends FR-8.2). Switching the active camera shall replace the target along with the rest of that camera's inputs; another camera's stored target shall not surface on it, and per-camera persistence shall not be seeded from session-global last-used target memory. (Persona 1.3)

- **FR-9.6** While manually adjusting Base with a Target set, the photographer shall be able to read the total attenuation needed for that Target, including the selected film reciprocity correction, without the app selecting filters or changing the shot. Guidance shall remain useful when the available filters cannot realize that attenuation. (Scenarios 1, 2, 9)
- **FR-9.7** Required attenuation shall be distinguishable from the current mounted total, shall report unavailable numeric guidance honestly, and shall identify numeric continuation beyond source range. The photographer shall be able to disable this guidance through a preference retained across cameras and relaunch. (Scenarios 1, 2)

---

### 3.10 Shooting Collections

- **FR-10.1** The system shall let the photographer preserve selected terminal
  History events as a Collection and revisit individual captured records
  after app restart, independently of History removal. (Scenario 11)
- **FR-10.2** The system shall preserve each event in at most one Collection
  without changing ordinary timer operation or inventing unavailable shooting
  information. (Scenario 11)
- **FR-10.3** The system shall help the photographer select related History
  events through a visible time-based suggestion that requires an explicit
  action to apply and remains individually adjustable before saving.
  (Scenario 11)

## 4. Non-functional requirements

### 4.1 Determinism

- **NFR-D.1** Reciprocity evaluation, exposure calculation, and timer state-machine transitions shall be deterministic functions of their inputs. The current time is always supplied by the caller, never read from an ambient source inside the evaluator. The same input shall always produce the same output.
- **NFR-D.2** Persisted formats shall round-trip without loss — encoding a snapshot and decoding it back shall produce a value indistinguishable from the original.

### 4.2 Type safety

- **NFR-T.1** Illegal state combinations shall be unrepresentable. A reciprocity result cannot simultaneously be quantified and limited-guidance; a timer cannot simultaneously be running and paused. Where the language supports it, this is enforced at compile time.
- **NFR-T.2** Once an integrity invariant has been raised from a runtime check to a structural one, code patterns that would silently lower it back to a runtime check shall be blocked from re-entering the codebase. The mechanism (lint, code review, type-system feature) is a downstream choice; the obligation is that the regression cannot land unnoticed.

### 4.3 Architectural fitness

- **NFR-A.1** Production code shall not detect whether it is running under tests. The seam between production and test collaborators is dependency injection, not runtime branching.
- **NFR-A.2** Concerns that belong to a specific external surface (lock-screen widget, notifications) shall not leak into the view model. Each external surface has a dedicated owner.
- **NFR-A.3** Feature-scoped state shall be partitioned so no two features depend on each other directly. Cross-feature wiring is the responsibility of a composition seam. (The current decomposition is described in `docs/architecture/Architecture.md`.)
- **NFR-A.4** A view shall observe at most one feature's state directly. Cross-cutting display state is composed at a higher seam.

### 4.4 Verification

- **NFR-V.1** Domain and policy logic shall have unit-test coverage that materially detects regressions on the values the user sees. The numeric target is recorded in `docs/verification/Strategy.md`.
- **NFR-V.2** Type-driven changes (reciprocity result form, timer state representation) shall be guarded by mechanisms that prove the externally observable behavior is unchanged across the change.
- **NFR-V.3** Cross-cutting display state — what the calculator screen shows in each user scenario — shall be locked so an internal restructure cannot silently alter what the user sees.
- **NFR-V.4** Cross-platform parity fixtures shall be consumed by the iOS test suite so a fixture mutation surfaces against the runtime immediately, not at port time.
- **NFR-V.5** Managed-camera persistence shall retain the official 0.8.0 platform fixtures defined in `docs/verification/Strategy.md` that represent the supported fixed-slot storage shape, including configured digital and film camera state. Both platforms shall migrate that fixture to the current schema in automated tests. Each later official managed-camera release adds its own retained fixture. When those tests pass, installed-data upgrade testing may cover only the latest official release to the candidate release. Exact fixture contents, routes, and installed-upgrade procedure belong to `docs/verification/Strategy.md`.

(Verification mechanisms are described in `docs/verification/Strategy.md`.)

### 4.5 Performance

- **NFR-P.1** A single reciprocity evaluation shall fit comfortably within the interactive frame budget on supported devices. Re-measurement is required when the dataset grows by an order of magnitude or a new estimation family is introduced.
- **NFR-P.2** The user-input live preview shall not stutter on the launch catalog or any catalog of comparable size.

### 4.6 Persistence stability

- **NFR-S.1** Storage locations for persisted state are stable contracts. Renaming a storage location is a breaking change that requires explicit migration consideration.
- **NFR-S.2** Persisted shapes evolve only via backward-compatible additions. The decoder accepts every older shape named by the applicable migration contract; the encoder may stop writing a deprecated field only when that contract still restores each supported snapshot correctly.
- **NFR-S.3** The current managed-camera release accepts the fixed-slot storage shape represented by the official 0.8.0 platform fixtures defined in `docs/verification/Strategy.md` and initializes required companion state before its payload becomes authoritative. Beginning with the first official managed-camera release, every later official managed-camera schema version shall add an explicit ordered migration path that carries the independent automatic-name sequence before the newer payload becomes authoritative.

---

## 5. Out of scope (current release)

The product intentionally excludes:

- Aperture and ISO controls in the variable section. The four-variable model from wiki 3866625 is reserved for a future Epic; the current release is base-shutter + ND only.
- Free-text shutter input.
- A user-facing exposure scale selector. The shipping calculator runs only on the 1/3-stop scale; a Full / 1/2 / 1/3 stop preference is reserved for a future Settings surface (see [Exposure Calculator spec](../specs/calculator/exposure.md)).
- Dropping a film selection by tapping outside a sheet without explicit confirmation. The "Clear" affordance is the only way to remove a selection.
- Timer queueing / chaining (start B when A finishes). Multi-timer is independent timers running in parallel, not a sequence.
- Studio strobe / flash duration modes.
- Video mode / cinematography.
- Cross-device sync. Each phone keeps its own catalog and persisted state. Remote sharing of user-authored custom reciprocity profiles is also out of scope; FR-2.9/FR-2.15 cover local authoring only.
- Broad film-inventory management beyond the picker's select / create / edit / delete affordances. Bulk import/export, tagging, and per-stock notes outside the custom-profile editor are not part of this release.
- TCA / Redux-style global stores.

---

## 6. Open questions and reserved decisions

These are not requirements — they are points where the wiki / tickets reserve a future decision. Listed here so they don't drift into implicit requirements.

- **Color correction metadata.** Velvia-style "M color correction" is mentioned in wiki 15138817 but has no schema entry yet.
- **Aperture / ISO variable model.** Wiki 3866625 proposes a four-variable derivative model; the current release does not implement it.

---

## 7. Living document

This file is the *requirements* layer. It sits between the user-need ground truth (the wiki problem statement) and everything downstream of requirements. References to downstream documents (architecture, specs, verification) are navigational only. Update triggers:

- A new user scenario is added, or a scenario is closed (e.g. a previously-reserved capability ships).
- A new functional requirement is introduced or an existing one is retired.
- A non-functional requirement threshold changes (e.g. coverage target raised, perf budget tightened).
- An open question (§6) is resolved.

Each update shall cite the wiki page or PR that drove it.

---

## 8. Sources of intent (reference)

The product intent is anchored in the wiki. For implementation and
conflict resolution, follow the source-of-truth order in `AGENTS.md`;
the wiki references below are supporting product-intent sources.

- Wiki 3244033 — 사진가용 타이머 앱 — 문제 정의 (the seven problems this app addresses)
- Wiki 3375105 — 제품 방향 초안 (product direction)
- Wiki 3866625 — 화면 흐름 초안 (single screen unifies calculation and execution)
- Wiki 16482307 — Film Selection and Reciprocity Calculator UI (workflow direction, terminology)
- Wiki 9601025 — Bottom Sheet UI Architecture (historical; the timer workspace shell has since moved to a compact dock plus a full-screen Timers workspace, see `docs/specs/timers/workspace.md`)
- Wiki 8847362 — Floating Timer Dock UI Design (historical multi-timer surface design; superseded in the same move)

These are *reference material*, not normative. The seven problems from wiki 3244033 are the user-need ground truth that every requirement traces back to.
