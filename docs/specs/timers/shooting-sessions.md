<!-- Copyright © 2026 Sangwook Han -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Automatic Shooting Sessions

**Status: Proposed revision for initial approval.**

| Prefix | Owns |
| --- | --- |
| SESSION | Session identity, eligibility, and independence from timer execution |
| SESSION-LINK | Automatic membership and activity boundaries |
| SESSION-BROWSE | Session identification and navigation from History |
| SESSION-NOTE | The text note kept with a session, its retention and durability |
| SESSION-PERSIST | Membership durability and failure behavior |
| SESSION-DEBUG | Shortened session windows in iPhone debug builds |
| SESSION-AVAIL | The shooting record feature flag: which builds provide the capability, and what an off build keeps |

## Purpose

A photographer uses timers normally and later reopens the records from the
same shooting activity together, without a mandatory session setup or end
procedure. The photographer can also keep a written note with that activity
and read it later, and can start by writing the note before any timer. A session represents inferred shooting context, not proof that
all exposures were made at one place or on one physical outing.

## Requirements

### Availability

- **SESSION-AVAIL-001** — This capability is behind the shooting record
  feature flag (`cross-cutting/feature-flags.md`). Under FLAG-002 it is on
  in development (debug) builds and off in every release build, on iOS and
  Android alike, on every distribution path.
- **SESSION-AVAIL-002** — Every other requirement in this document applies
  only while the capability is on. Where `shooting/reset.md` and
  `timers/workspace.md` name the note action or session entries, those
  clauses apply to the controls that remain while it is off.
- **SESSION-AVAIL-003** — While off, no session surface shall be present: the
  shooting-screen note action and its input, session names and the pending or
  unassigned cues on Timer records, session links and destinations, session
  entries in History, the History card of WORKSPACE-036, assignment retry,
  and the debug toggle of SESSION-DEBUG-001. No empty space shall be kept for
  a removed surface. On the shooting screen the camera name shall take the
  note action's width and Settings shall stay in place.
- **SESSION-AVAIL-004** — While off, starting or repeating a timer shall
  record no session activity and create no membership or unfinished
  assignment. Unfinished assignments shall not be retried, and notes shall
  be neither read nor written.
- **SESSION-AVAIL-005** — Being off shall not change ordinary timer use:
  starting, the notice and stopped countdown when a new Timer record cannot
  be saved (SESSION-PERSIST-007), the handling of a change that cannot be
  saved (TIMER-SAVE in `timers/lifecycle.md`), pausing and resuming, the
  pause deadline and automatic cancellation under `timers/lifecycle.md`,
  repeating, deleting, alerts, and the chronological History of
  WORKSPACE-011 and WORKSPACE-012.
- **SESSION-AVAIL-006** — Being off shall not delete, rewrite, or convert
  stored session identities, confirmed memberships, unfinished assignments,
  recorded activities, or notes, and shall not change the stored format.
  Saving and removing timers while off shall keep the stored session data of
  every surviving Timer record, and every note, as it was.
- **SESSION-AVAIL-007** — When the capability is on again over the same
  data, confirmed memberships and notes shall appear as they were, and
  unfinished assignments from before shall be retried under
  SESSION-PERSIST-004. Timers started while off shall stay unassigned under
  SESSION-012 and shall not count as session activity.
- **SESSION-AVAIL-008** — A development build provides the part of this
  capability its platform has implemented. iPhone implements this document.
  Android has not implemented sessions yet, so its development build has no
  session surface; SESSION-AVAIL-001 still fixes its release builds as off.
- **SESSION-AVAIL-009** — The shooting record feature flag covers the whole
  shooting record capability, not only the requirements in this document
  today. Under FLAG-005 and FLAG-006, every part added later, on either
  platform, shall be behind the same flag from its first build, and the
  flag stays until the capability as a whole is approved for release.

### Identity and scope

- **SESSION-001** — Starting an eligible timer shall automatically obtain a
  session membership without requiring the photographer to start or end a
  session separately.
- **SESSION-002** — A session shall have a stable identity. A timer shall
  belong to at most one session. An unfinished assignment shall be distinct
  from a confirmed membership.
- **SESSION-003** — Once assigned, a timer shall retain its membership
  across its running, paused, completed, canceled, and restored states.
- **SESSION-004** — Automatic pause cancellation shall preserve the record
  in its original session with its captured identity and remaining exposure
  time. Cancellation shall not constitute new shooting activity.
- **SESSION-005** — A rejected timer start shall create neither a new
  shooting activity nor a new session membership, and shall not change
  existing memberships.
- **SESSION-006** — Repeating a timer shall evaluate the new timer as a new
  start. It shall not inherit the source record's session merely because
  the source setup was copied. The source record retains its membership.
- **SESSION-007** — Camera identity and captured labels remain governed by
  `shooting/camera-slots.md` and `timers/lifecycle.md`. Display names,
  camera-list positions, and film labels shall not substitute for camera
  identity when identifying records for grouping.
- **SESSION-008** — A manual timer shall participate in the same time-only
  grouping as calculator-bound timers, without acquiring an inferred camera
  or film identity from the currently active camera.
- **SESSION-009** — Location denial, unavailability, or acquisition delay
  shall not prevent timer use or access to existing History.
- **SESSION-010** — Missing historical location shall not be fabricated
  from the current device location, camera name, or display text. This
  capability shall neither acquire location nor use its presence, absence,
  or value to change session membership.
- **SESSION-011** — Introducing sessions shall preserve pre-existing valid
  Timer records, their identities, captured metadata, and History ordering.
- **SESSION-012** — Pre-existing records without membership shall remain
  individually readable and explicitly unassigned. They shall not receive
  automatic retrospective membership. Missing membership alone shall not
  make a record corrupt or cause a current start to join legacy History.

### Time-only linking

The connection window W is one hour and the maximum admission span M is
eight hours. These windows govern activities, not timer duration or
completion. An activity is a successful new timer start or a note saved from
the shooting screen under SESSION-NOTE-015. The debug-only alternative is defined below.

- **SESSION-LINK-001** — Only a successful new timer start, using its
  original start time, and a note saved from the shooting screen, using the
  time defined in SESSION-NOTE-015, shall count as activity for automatic
  assignment. A retained Timer record counts as start activity even while its session
  assignment is pending.
- **SESSION-LINK-002** — The candidate shall be the session of the most
  recent activity. Assignment shall not search older sessions by
  camera, reactivate a historical session, or merge existing sessions.
  Pending assignment shall not cause a retained recent start to be skipped:
  if A starts at 09:00 and its record is saved with assignment pending, and
  B starts at 09:30, recovery shall assign both to the same session under
  the normal time rule.
- **SESSION-LINK-003** — A new activity shall join that candidate only when
  its elapsed time since the most recent activity is nonnegative
  and no greater than the one-hour connection window W, and its elapsed
  time since the candidate's first activity is less than the eight-hour
  maximum admission span M. Otherwise it shall begin a distinct session.
  For a note saved from the shooting screen, this rule is evaluated once,
  at the time its input opens, under SESSION-NOTE-014.
- **SESSION-LINK-004** — M shall bound admission of new records, not timer
  execution or the final completion time of a member. A member timer may
  continue past M and retain its original session. A 25-hour timer started
  at 09:00 and another started at 09:50 shall therefore share a session;
  the long duration is not a separate reason to reject the second start.
  Repeated activities within W shall not extend admission beyond M.
- **SESSION-LINK-005** — The time rule shall apply across alternating
  cameras and overlapping timers, including starts before any earlier
  timer completes. Simultaneous starts shall resolve deterministically
  using stable creation order and timer identity rather than their input
  array order. The resulting membership shall remain the same when the
  same simultaneous records are presented in a different input order.
- **SESSION-LINK-006** — Pausing, resuming, continued running, completion,
  manual or automatic cancellation, viewing, and restoration shall not
  renew the connection activity or change an existing membership. A long
  running or abandoned paused timer shall not bridge otherwise separate
  shooting activity.
- **SESSION-LINK-007** — Midnight and a change of display time zone alone
  shall not split a session. An activity earlier than the previous activity
  time shall begin a distinct session rather than count as a valid nonnegative
  gap. For a note saved from the shooting screen, this comparison is made only
  when its input opens. A later clock change shall not change the session
  fixed under SESSION-NOTE-014.
- **SESSION-LINK-008** — Removing a timer shall not reassign surviving
  records or merge sessions. Deletion shall not rewind the already-established admission boundary. A session
  with neither surviving Timer records nor a note shall not appear as an
  openable empty result. SESSION-NOTE-006 and SESSION-NOTE-007 govern a
  session whose note outlives its Timer records.

### Browsing

- **SESSION-BROWSE-001** — Timer records in the default History shall retain
  their terminal time ordering and deterministic tie behavior under
  `timers/workspace.md`. Session presentation shall not reorder records into
  contiguous blocks.
- **SESSION-BROWSE-002** — A photographer shall be able to identify a
  record's session and open that session from History using a visible text
  cue and an accessible action. Color shall be supplementary only.
- **SESSION-BROWSE-003** — Session cues shall distinguish sessions on the
  same date and remain distinguishable from individual timer sequence
  numbers. Assistive technology shall identify the session and open action.
  Session cues remain subject to the existing timer-cell dimension and
  accessibility requirements in `timers/workspace.md`.
- **SESSION-BROWSE-004** — The session destination shall show its member
  Timer records and allow return to History without changing timer state,
  identity, membership, or History order. The destination shall include
  active and terminal members in separate groups. Terminal members shall follow the same ordering as History;
  active members shall follow the existing active ordering. The destination
  shall also show the session's note under SESSION-NOTE-003.
- **SESSION-BROWSE-005** — A readable record with no confirmed membership
  shall not offer a misleading confirmed-session link. Absence of
  assignment shall not hide the record or prevent its existing actions.
- **SESSION-BROWSE-006** — A session with a note and no surviving member Timer
  records shall appear in History as one session entry. The entry shall show
  the visible session cue, the beginning of the note, and the session's
  creation time, which is the time of the session's first activity: the start
  of its first Timer, even after that Timer is removed, or the saved note that
  created the session. It shall be clear that this is a
  creation time and not an end time. The entry shall offer no Timer
  actions. A session shall have no session entry while a surviving Timer
  record has confirmed membership in it. A pending assignment alone shall
  not remove the entry.
- **SESSION-BROWSE-007** — Timer records and session entries shall share one
  History list, most recent first, using the terminal time of a Timer record
  and the creation time of a session entry. When these times are equal,
  Timer records come before session entries, and session entries resolve by
  stable session identity.
- **SESSION-BROWSE-008** — Opening a session entry shall show that session's
  destination, where its note can be read and changed. Opening the entry or
  changing the note shall not move the entry within History.
- **SESSION-BROWSE-009** — Clearing History shall not remove a session entry
  or a note. The clear action shall not be offered when History contains
  only session entries.

### Notes

- **SESSION-NOTE-001** — A session may have one text note. A photographer
  shall be able to write it, and later change its text, from that session's
  destination or from the shooting screen under SESSION-NOTE-014. Text that is empty or contains only whitespace shall not be
  saved.
- **SESSION-NOTE-002** — A note shall belong to exactly one session and
  retain its text as entered and its entry time. The entry time is when the
  photographer first asks to save the input that becomes that session's note.
  Retrying from that input or later changing the saved text shall not change
  it.
- **SESSION-NOTE-003** — A session shall show only its own note, with its
  entry time.
- **SESSION-NOTE-004** — Saving a note from a session destination opened other
  than by the shooting-screen note action, including the current session's,
  shall not count as shooting activity. It shall not change the session that a
  later Timer start joins, any membership, any Timer, or History order.
- **SESSION-NOTE-005** — Missing or denied location shall not prevent saving
  or reading a note. Notes shall not acquire or record location.
- **SESSION-NOTE-006** — Notes shall not be deleted automatically. Removing
  some or all of a session's Timer records, including by clearing History,
  shall retain its note and the note's link to that session. The only
  exception is an unreadable note file under SESSION-NOTE-011.
- **SESSION-NOTE-007** — A session shall remain while it has at least one
  Timer record or a note. A session with a note but no surviving Timer
  records shall keep its identity and visible session cue, and shall remain
  openable from History under SESSION-BROWSE-006 so that its note can be read
  and changed.
- **SESSION-NOTE-008** — A note or a change to it shall be presented as saved
  only once it can survive relaunch. When a save fails, an error dialog shall
  say that the note was not saved, and the entered text shall remain in the
  open input.
- **SESSION-NOTE-009** — A failed save shall leave any previously saved note
  unchanged. Retrying from that input shall save its current text.
- **SESSION-NOTE-010** — Each session's note shall be stored in its own file,
  separate from other sessions' notes, Timer records, and session
  memberships. Saving or failing to save or load one note shall not change or
  hide any of them. Recording the activity of a note saved from the shooting
  screen adds to the session data without changing existing memberships. When a session has no note file, the session shall have
  no note and existing records shall remain unchanged.
- **SESSION-NOTE-011** — When a session's note file cannot be read or
  decoded, an error dialog shall say that the note could not be loaded. After
  the photographer acknowledges it, the app shall continue as if that file
  did not exist. A note saved afterward in that session may replace the
  unreadable file. The per-record isolation and quarantine rules in
  `cross-cutting/persistence.md` do not apply to notes. Diagnostics shall not
  include note text.
- **SESSION-NOTE-012** — A session with no surviving Timer records whose note
  file exists but cannot be read or decoded shall keep its session entry,
  without note text, before and after the error is acknowledged. Opening the
  entry follows SESSION-NOTE-011. For SESSION-LINK-008, SESSION-NOTE-007, and
  SESSION-BROWSE-006 through SESSION-BROWSE-009, such a session counts as
  having a note. Other History content shall be unaffected.
- **SESSION-NOTE-013** — If a session's membership data cannot be recovered
  or was never saved, its note shall not be shown and no session entry shall be created from the
  note file, notwithstanding SESSION-NOTE-007. The note file shall not be
  deleted for that reason.
- **SESSION-NOTE-014** — The shooting screen shall offer a visible action,
  placed in the camera name row under RESET-005, that opens a note input
  without choosing a session.
  It shall be available whether or not any Timer or session exists. When an
  activity at that moment would join a session under SESSION-LINK-003, the
  action shall open that session's note, with its saved text if it has any.
  This includes a session whose Timer records were all removed, under
  SESSION-LINK-008. Otherwise the action shall open an empty input for a new
  session. The session shall stay fixed while that input is open, even if W or
  M elapses before saving. It shall be clear whether the input belongs to an
  existing or a new session. Opening or leaving the input without saving shall
  create neither a session nor an activity.
- **SESSION-NOTE-015** — Each successful save from that input shall record one
  activity in its session, at the time the photographer asked for that save.
  Retrying a failed save shall keep the time of its first request. Text that
  matches the saved note shall not be savable and shall record no activity.
  The first successful save for a new session shall create exactly one
  session, whose first activity is that save; later saves from the same input
  shall stay in that session. For example, a Timer started at 09:00, a note
  saved from the shooting screen at 09:50, and a Timer started at 10:30 shall
  share one session.
- **SESSION-NOTE-016** — Opening the input from the shooting screen shall place
  the cursor after the last character of any saved text and make the keyboard
  ready for typing. Opening a session destination in any other way shall not
  bring up the keyboard by itself.
- **SESSION-NOTE-017** — Saving a note from the shooting screen shall not
  change any Timer or existing membership, and shall not move an existing
  Timer, including a paused one, into the note's session.
- **SESSION-NOTE-018** — When the note's session is new or its membership is
  not yet durable, SESSION-NOTE-008 requires both the note and that session to
  survive relaunch before the note is presented as saved. A failed save shall
  create no additional visible session, and retrying shall create only one new
  session. For an existing session whose membership is not yet durable, that
  membership shall be made durable before the note is written; if that fails,
  the note shall not be written. When the session is already durable and only
  recording the activity fails, the note shall be presented as saved, and the
  activity shall still count and be recorded with the next successful save of
  session data. If the app terminates before then, that activity may be absent
  from later assignment; the note shall not be lost.
- **SESSION-NOTE-019** — When session data cannot be read, a save from the
  shooting screen shall fail under SESSION-NOTE-008 without replacing that
  data. If the data could not be read when the input opened, every save from
  that input shall fail, because its session is unknown. Opening the action
  again shall determine the session anew.

### Persistence and recovery

- **SESSION-PERSIST-001** — Timer identities, session identities, confirmed
  memberships, and recorded note activities shall survive termination and relaunch, including
  while member timers are running or paused.
- **SESSION-PERSIST-002** — Timer restoration follows `timers/lifecycle.md`.
  Its original completion or pause-expiration times shall not become new
  session activity when discovered on restore.
- **SESSION-PERSIST-003** — Failure to save or load session assignment shall
  not delete, duplicate, or hide otherwise-readable Timer records or
  overwrite previously confirmed memberships. History remains usable.
- **SESSION-PERSIST-004** — Retrying an interrupted or failed assignment,
  including after relaunch, shall complete the same logical assignment for
  the existing timer rather than create another timer or conflicting
  memberships. An already confirmed assignment shall remain unchanged.
- **SESSION-PERSIST-005** — An assignment shall not be presented as durably
  confirmed until it can survive relaunch. A pending assignment shall be
  visibly distinguishable and shall not require starting the timer again
  to retry. Failure to save a new timer itself shall not be represented as
  a durably saved record.
- **SESSION-PERSIST-006** — Unreadable or partially recovered session data
  shall not invalidate independently readable timer data. Retry shall not
  replace known valid membership with an empty result merely because a read
  failed. Existing additive evolution, per-record decode isolation, and
  quarantine rules remain owned by `cross-cutting/persistence.md`.
- **SESSION-PERSIST-007** — On confirmed failure to save a new Timer
  record, the user shall be told that the Timer could not start. Its new
  countdown shall stay stopped, existing paused timers shall remain paused
  subject to their own deadlines, and session activity shall remain
  unchanged. If the save outcome is uncertain, the system shall check
  whether that same Timer record was retained before retrying, so one
  logical start cannot create duplicate records. A change to another timer
  made before that retry settles the start under TIMER-SAVE-006 in
  `timers/lifecycle.md`. An assignment-only failure
  follows SESSION-PERSIST-003 through SESSION-PERSIST-005: the saved Timer
  continues to count as activity at its original start time, and membership
  is confirmed to the user only once durable.

### iPhone debug timing

- **SESSION-DEBUG-001** — An iPhone debug build shall expose one toggle,
  `Shorten session intervals`, under the Settings debug tools. The toggle
  shall not be available in a production build (SESSION-AVAIL-003).
- **SESSION-DEBUG-002** — With the toggle off, W is 3,600 seconds and M is
  28,800 seconds. With it on, W is 60 seconds and M is 480 seconds. All
  other admission rules remain identical, including gap ≤ W and span < M.
- **SESSION-DEBUG-003** — A mode shall apply from the first start in an
  independent timing comparison. For starts at 0 and 70 seconds, normal
  mode shall produce one session and shortened mode two sessions.
- **SESSION-DEBUG-004** — Starting at 0 seconds and every 50 seconds through
  450 seconds shall keep those records in one session in both modes.
  Independently adding a last start at 479 seconds shall retain that
  session in both modes. Adding it at 480 seconds shall retain the session
  in normal mode and create a new session in shortened mode. Previously
  assigned records shall retain their memberships.
- **SESSION-DEBUG-005** — Changing the toggle shall not recalculate existing
  memberships. Two starts 70 seconds apart that shared a session before
  normal-to-shortened switching shall keep their individual session
  identities. Two starts that belonged to distinct sessions before
  shortened-to-normal switching shall remain distinct. Each timer's
  identity and session identity shall survive relaunch unchanged.
- **SESSION-DEBUG-006** — The toggle shall not alter timer countdowns,
  exposure calculations, alerts, device time, or the fixed two-minute
  pause deadline. In both switch directions, without another timer start,
  a paused timer shall remain Paused at 119.999 seconds after pausing and
  become Canceled at exactly 120 seconds, preserving timer identity,
  session identity, and frozen remaining exposure at cancellation.
- **SESSION-DEBUG-007** — The debug surface shall provide interval shortening
  only. It shall not add scenario selection, automatic test execution,
  prepared-data loading, a separate test workspace, or guided test flows.

## Non-goals

- Changing calculation, timer transitions, the pause deadline, or alerts.
- Requiring location permission or a separate session setup to use timers.
- Multiple notes in one session, deleting a note, and recording a note's
  location.
- Preserving or recovering an unreadable note file.
- Photos, manual Collection management, session merge or split,
  export, synchronization, or automatic record expiry.
- Replacing chronological History with a session-sorted default list.
- Inferring whether short-gap home tests and a later outing are different
  activities. They follow the same time-only rule; no optional manual
  session-start boundary is introduced in this increment.
