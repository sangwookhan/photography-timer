# AGENTS.md

This file is the canonical operating manual for any AI agent (Claude
Code, Codex CLI, or others) working in this repository. `CLAUDE.md`
is a symbolic link to this file so the two auto-loaded surfaces stay
in sync.

## Purpose

This repository uses a multi-role execution workflow with two
supported pipelines:

- **Three-role pipeline** — ChatGPT → Claude Code → Codex CLI
- **Two-role pipeline** — ChatGPT → Codex CLI (Codex CLI acts as
  both planner and implementer)

For ticket work, **behavior authority lives in the living
specification layer** — `docs/requirements/Requirements.md` and
`docs/specs/**` (see Documentation map below and
`docs/development/SpecificationWorkflow.md`). The **execution-ready
task spec** is the implementation/delivery plan derived from that
layer: it sequences the work and states scope, protected areas, and
review checkpoints, but it does not itself define product behavior.
That spec MAY be authored by Claude Code (three-role) or by Codex CLI
itself (two-role). In either case the spec should reflect the product
intent, UX direction, and higher-level architectural guidance
prepared by ChatGPT, and stay consistent with the current living
specs. Raw Jira and Confluence pages are supporting references unless
the user explicitly says otherwise.

---

## Role Responsibilities

Roles are described as **capabilities**, not fixed positions. In the
two-role pipeline, Codex CLI inherits the Claude Code capabilities
in addition to its own.

### ChatGPT

- Defines product intent, UX direction, and senior architectural
  constraints
- Clarifies goals, non-goals, and acceptance expectations
- Provides high-level tradeoff decisions when product or design
  intent matters

### Claude Code (when present in the chain)

- Converts ChatGPT guidance into execution-ready implementation tasks
- Defines implementation scope, sequencing, review checkpoints, and
  protected areas for the current task
- Acts as the escalation point for implementation ambiguity,
  delivery planning, and task management
- May implement directly when appropriate, but remains responsible
  for architectural coordination

### Codex CLI

- Treats the execution-ready task spec as the immediate
  implementation guide
- In the two-role pipeline, ALSO authors that spec from ChatGPT
  guidance before implementing
- Restates the goal, scope, and protected areas before changing code
- Implements with minimal scope, adds focused verification, and
  reports concrete outcomes
- Does not expand scope without escalation

---

## GitHub Access for Coding Agents

- Claude Code and Codex CLI must use only the `gh` and `git` command-line tools for all access to github.com, including repository, branch, commit, pull request, review, comment, file, and release operations.
- Do not use a GitHub connector, browser UI, direct HTTP/API client, or another tool to access github.com from Claude Code or Codex CLI.
- This restriction applies to Claude Code and Codex CLI coding-agent workflows; it does not define which connected tools ChatGPT may use under its own instructions.

---

## Repository Context

- Primary product target: iPhone app
- iOS stack: Swift, SwiftUI, Xcode project
- iOS workspace entry point: `ios/PTimer.xcodeproj`
- iOS main app scheme: `PTimer`
- Reusable logic package: `ios/PTimerKit` (SwiftPM). Libraries:
  `PTimerCore` (Foundation-only calculation/state engine) and
  `PTimerKit` (app logic, presenters, view models, SwiftUI
  components), consumed by the app target. The package declares
  macOS so its tests run off-simulator and the compiler polices the
  no-UIKit layer boundary.
- iOS test targets:
  - `ios/PTimerKit/Tests` (`PTimerCoreTests`, `PTimerKitTests`) —
    the large majority of tests; run via `swift test`, no simulator
  - `ios/PTimerTests` — app-hosted; reserved for OS-boundary
    behavior (see test placement rule under Build and Test Commands)
- iOS automated tests use `XCTest`
- Secondary platform: native Android app (`android/`, Kotlin +
  Jetpack Compose, Gradle; MVP implementation, in active development
  toward parity with iOS). Android build entry point:
  `android/build.gradle.kts`; app module: `android/app`.

iOS sources live under `ios/`. Android sources live under `android/`.
Shared cross-platform fixtures live at `shared/test-fixtures/`.
Existing product documents live under `docs/`. Operational workflow
guidance may live at repository root and `.codex/`; see Task Spec
Location below for what does — and does not — belong under
`docs/tasks/`.

PTimer is a portrait-only app for film photography exposure
calculation and countdown timers, shipping on iOS with a native
Android counterpart (see Repository Context above). The architecture
has strict layer boundaries (one-way reads, single-owner state,
dedicated coordinators for external surfaces) and a small set of
fitness rules enforced via SwiftLint.

The current structure — layer-by-layer file ownership, dependency
direction, naming conventions, and source-of-truth ownership table —
lives in [`docs/architecture/Architecture.md`](docs/architecture/Architecture.md).
Read that document when you need to know which file owns which
responsibility.

---

## Source of Truth Order

Two distinct questions get different orderings: what the product
*should do* (behavior authority), and how a specific ticket's work
gets planned and delivered (delivery guidance). Conflating the two —
treating ChatGPT guidance or a task spec as if it could independently
outrank an approved living spec — is not correct; see
`docs/development/SpecificationWorkflow.md` §6 for the canonical
version of the behavior-authority ordering below.

### Behavior authority — what the product does

1. An explicit user decision in the current conversation.
2. Approved current product specifications
   (`docs/requirements/Requirements.md`, current `docs/specs/**`; see
   Documentation map below).
3. Current source implementation and tests — evidence, not an
   automatic override of an approved spec.
4. Historical material (Jira, Confluence, prior task specs, prior
   agent reconstructions) — supporting evidence only.

ChatGPT's product intent, UX direction, and senior architectural
guidance is not a separate tier that can override an already-approved
living spec on its own. It informs what gets *proposed* into tier 2,
through the Spec PR process (`docs/development/SpecificationWorkflow.md`
§10). If ChatGPT's guidance disagrees with an approved spec, that
disagreement is a Spec PR revision, and — if it is a genuine product
ambiguity — a decision for the user (workflow §8/§9), not something
resolved ad hoc by picking whichever guidance arrived most recently.

### Delivery guidance — how the work gets planned and done

These do not define product behavior; they plan and constrain how an
already-decided behavior gets implemented, and none of them may be
used to override tier 1–2 above:

- **Execution-ready task spec** — scope, sequencing, protected areas,
  and verification plan for a specific ticket, derived from the
  approved living spec above (never a substitute for it).
- **`docs/architecture/**`** — implementation constraints (module
  boundaries, layering, naming).
- **Jira ticket** — supporting reference for delivery context.
- **Confluence page** — supporting reference for delivery context.
- **Existing implementation details not covered above.**

If Jira or Confluence wording conflicts with an approved living spec
or the execution-ready task spec, the living spec wins per Behavior
authority above, and the task spec is revised to match. A
disagreement between the execution-ready task spec and an approved
living spec is not resolved by defaulting to the task spec — escalate
it (see Escalation Triggers below and
`docs/development/SpecificationWorkflow.md` §6/§8).

---

## Required Working Style

Use the [AIDD workflow](docs/development/AIDDWorkflow.md) for ticket
planning, implementation, verification, and handoff. Keep user problems
in Epics and Stories. Review vertical slices with the user and keep
technical tasks in a private plan. Apply the
[skill selection and handoff rules](docs/development/AIDDSkills.md)
when choosing planning or execution procedures. Unattended work requires
an explicit delegation with limits. A tool's defaults grant no authority.

For each ticket:

1. Read the execution-ready task spec first, alongside the behavior
   it targets. If the task/Code PR consumes an open Spec PR
   (`docs/development/SpecificationWorkflow.md` §10), read the exact
   approved Spec PR revision (commit SHA) recorded by the Code PR. If no
   Spec PR is in play because the capability contract is already merged,
   read the relevant `docs/specs/**` content at the `main` baseline
   commit recorded by the Code PR. For every other capability the ticket
   does not touch, `main`'s current living spec remains the baseline.
2. Restate the goal, scope, and protected areas
3. Limit changes to the declared scope
4. Do not broaden the task through interpretation
5. Add or update focused tests where behavior changes
6. Run relevant verification before finishing
7. Report summary, tests, and remaining risks

Implementation should follow the living spec (the exact approved Spec
PR revision when one applies, per step 1 above) and the execution
scope captured in the task spec.

When something is unclear, say what is ambiguous instead of guessing.

### Single-platform implementation until UI approval

For new or changed UI, declare one review platform and limit feature
implementation and verification to that platform until the user approves
the actual UI. Start other-platform implementation only after that approval,
using the approved UI and behavior contract. Spec approval or passing tests
alone does not satisfy this UI checkpoint. See
`docs/development/SpecificationWorkflow.md` §10.


---

## Scope Discipline

- Do not change app behavior outside the prepared task scope
- Do not mix opportunistic cleanup into focused ticket work
- Do not rename, move, or restructure files without task-level
  approval
- Prefer the smallest change that satisfies the spec

If a task is UI-only, do not touch policy, calculation, or
persistence code.
If a task is policy-only, do not reshape unrelated UI or copy.

Documentation-only changes do not require app test execution.

---

## Behavioral Guardrails

These guardrails apply across every ticket and complement the
Required Working Style and Scope Discipline sections. They exist
to reduce common LLM coding mistakes; for trivial tasks, use
judgment.

### Think before coding

- State assumptions explicitly before implementing. If a key input
  is uncertain, name it instead of guessing.
- When multiple reasonable interpretations exist, present them
  rather than silently picking one.
- When a simpler approach exists, say so — push back on
  overcomplication, even if the brief implies otherwise.
- If something is unclear, stop and name what is confusing. Do not
  hide confusion behind speculative code.

### Simplicity first

- Write the minimum code that satisfies the spec. No speculative
  features, configurability, or abstractions for single-use code.
- Do not add error handling for scenarios that cannot occur within
  the declared scope (see also `docs/conventions/ErrorModel.md`).
- If the change feels long for what it is, rewrite it shorter
  before reporting it. Ask: "Would a senior engineer call this
  overcomplicated?"

### Surgical changes

Reinforces the Scope Discipline section above:

- Match the surrounding style even if you would write it
  differently elsewhere.
- Do not "improve" adjacent code, comments, or formatting.
- Remove imports, helpers, and variables that YOUR change made
  unused. Do not delete pre-existing dead code that your change
  did not orphan — mention it in the final report instead.
- Every changed line should trace directly to the declared task
  scope.

### Goal-driven execution

- Convert each task into a verifiable success criterion before
  starting:
  - "Add validation" → "Write tests for invalid inputs, then make
    them pass"
  - "Fix the bug" → "Write a test that reproduces it, then make it
    pass"
  - "Refactor X" → "Tests pass before and after, behavior unchanged"
- For multi-step work, write the plan as `Step → verify: check`
  pairs so each step has a concrete checkpoint. This feeds the
  verification step in Required Working Style and the test-run
  expectations under Build and Test Commands.

---

## Protected Areas

The following behaviors must not be changed without explicit
task-level authorization:

- Exposure calculation rules (`ExposureCalculator.calculate`,
  snap-to-full-stop, `stabilityEpsilon`)
- Reciprocity policy evaluation order and result semantics
  (`ReciprocityCalculationPolicyEvaluator`)
- Confidence presentation mapping (`ReciprocityConfidencePresentation`)
- Timer runtime semantics (pause/resume/complete state machine,
  `TimerManager`)
- Persistence and restore contracts (snapshot schemas, UserDefaults
  keys)

Protected Areas carry a stronger form of the spec-precedence rule
(see below): a spec change requires an explicit ticket; do not
silently re-derive behavior from code.

---

## Architecture Expectations

Respect separation of concerns between:

- app and composition
- domain and policy logic
- presentation and formatting
- state coordination / view model layers
- SwiftUI view rendering
- persistence and restore behavior

Avoid:

- business logic in SwiftUI views
- duplicate formatting or mapping paths
- weakening domain rules for UI convenience
- silent behavior expansion

---

## Build and Test Commands

Commands are run from the repository root. Cross-platform fixtures
stay at the repo root under `shared/test-fixtures/`.

### iOS

```bash
# Run the package tests (the large majority; no simulator needed)
swift test --package-path ios/PTimerKit

# Run a single package test class
swift test --package-path ios/PTimerKit --filter <ClassName>

# Run all app-hosted tests (OS-boundary suites)
cd ios && xcodebuild -project PTimer.xcodeproj -scheme PTimer \
  -testPlan PTimer \
  -destination 'platform=iOS Simulator,name=iPhone 17' test

# Run app-hosted tests without a test plan (same scheme, ad-hoc)
cd ios && xcodebuild -project PTimer.xcodeproj -scheme PTimer \
  -destination 'platform=iOS Simulator,name=iPhone 17' test

# List available simulator destinations
cd ios && xcodebuild -showdestinations -project PTimer.xcodeproj -scheme PTimer
```

If `iPhone 17` is unavailable, choose any available iPhone simulator
from the destinations list.

To run a single app-hosted test class, add
`-only-testing PTimerTests/<ClassName>` to the `xcodebuild` command.

A full verification run is BOTH commands: `swift test` for the
package targets and `xcodebuild … -testPlan PTimer test` for the
app-hosted remainder. Running only the app test plan covers a small
minority of the suite.

Test placement rule (PTIMER-174):

- A test lives in the test target of the module that owns its
  subject (`PTimerCoreTests` / `PTimerKitTests`).
- App-hosted `ios/PTimerTests` is reserved for OS-boundary behavior:
  the RunLoop-based `TimerManager` coordinator, ActivityKit /
  Live Activity, `UIApplication`, concrete UserDefaults stores, the
  SwiftUI shell, and RecordReplay.
- Timer test-double boundary: `FakeTimerManaging`
  (PTimerKitTests support) records starts only — never add
  time-advance or state-transition behavior to it. Tests that need
  transitions use `RuntimeBackedTimerManaging`, which wraps the real
  `TimerRuntime`.

iOS verification guidance:

- Domain or policy changes require unit/regression tests
- View model changes require state-oriented tests
- UI composition changes should include targeted verification where
  possible
- Documentation-only changes do not require app test changes, but
  the final report should say that no runtime behavior was modified

### Android

```bash
cd android && ./gradlew assembleDebug          # build debug APK
cd android && ./gradlew test                   # unit tests
cd android && ./gradlew lint                   # Android Lint
cd android && ./gradlew installDebug           # install on device/emulator
```

Requires JDK 17 or newer (Android Studio's bundled JBR is
sufficient; for CLI builds, point `JAVA_HOME` at a JDK 17+ install)
and `ANDROID_HOME` pointing at the Android SDK (or
`android/local.properties` with `sdk.dir=<path>`).
`connectedAndroidTest` is not part of the current Definition of Done;
gate it when instrumented UI tests are introduced.

Prefer opening the repository root in Android Studio when reviewing
Git history across both platforms. If you open `android/` directly
and Git history is not visible, add the parent repository directory
as a Git root from *Preferences/Settings → Version Control →
Directory mappings*. Do not initialize a new Git repository inside
`android/`, and do not commit `android/.idea/`.

### Linting

A baseline `.swiftlint.yml` lives under `ios/`. The Phase 0 baseline
is intentionally relaxed to avoid churn; size and complexity
thresholds may be tightened as the codebase evolves. Run locally
from the repository root:

```bash
cd ios && swiftlint lint
```

CI integration is deferred until the platform decision (GitHub
Actions, Xcode Cloud, or local hooks only) is resolved.

---

## Task Spec Location

This repository is public. Keep ticket-specific task specs and worklogs
private. For work spanning sessions, preserve the plan, evidence, and
recovery point outside temporary or automatically cleaned workspaces.
Do not commit them under `docs/tasks/` or anywhere else in the public tree.

- Do not commit internal task, worklog, review, or handoff documents
  (including ChatGPT / Claude / Codex conversation or planning logs)
  to this repository.
- Any product intent, requirement, or architectural decision that
  should outlive a ticket belongs in the public spec/requirement
  docs (`docs/requirements/`, `docs/specs/`, `docs/architecture/`),
  not in a task note — update the relevant doc directly instead of
  leaving the rationale only in ticket scratch material.
- PR descriptions must include user test steps.
- Jira/PR delivery reports should cover what changed, why it
  matters, verification performed, and remaining follow-up — kept in
  the PR/ticket system, not as a committed file.
- Ignore macOS/temp/archive artifacts (`.DS_Store`, `__MACOSX`,
  generated zip leftovers) — never commit them.
- Keep changes surgical and source-verified per the Behavioral
  Guardrails above.

---

## Companion Docs and Conventions

### Documentation map

Each document has a single role; cross-document references stay
single-rooted on the English paths.

- **`docs/requirements/Requirements.md`** — user-scenario-driven
  requirements layer between the user-need wiki and the behavior
  contracts. Personas, core scenarios with goals + steps + boundary
  conditions, functional requirements ("system shall …" with
  scenario back-references), non-functional requirements
  (determinism, type safety, architectural fitness, verification,
  performance, persistence stability), and explicit out-of-scope /
  reserved decisions. Read this first when answering "what does the
  app need to do, and why".
- **`docs/specs/**`** — behavior contracts, organized by product
  capability (`calculator/`, `shooting/`, `reciprocity/`, `timers/`,
  `cross-cutting/`; see `docs/specs/README.md` for the capability
  map). Authoritative description of *what* the system does, written
  so the documents survive refactoring. Specs deliberately contain no
  code identifiers, file paths, line numbers, ticket references, or
  architecture/module-ownership detail. Specs realize the
  requirements above at contract level, one capability file at a
  time. `docs/development/SpecificationWorkflow.md` governs how these
  files are created, changed, and reconciled against historical
  material — read it before editing anything under `docs/specs/`.
- **`docs/architecture/Architecture.md`** — current code structure:
  layer stack, file-level responsibilities, dependency direction,
  source-of-truth ownership, naming conventions, and architectural
  fitness rules. Read this when you need to know which file owns
  which responsibility.
- **`docs/verification/Strategy.md`** — five-layer verification
  strategy. `docs/verification/{BackgroundNotificationDelivery,RelaunchRestore}.md`
  are rerunnable manual procedures.
- **`docs/conventions/ErrorModel.md`** — when to use `Optional`,
  `throws`, `Result`, and `precondition` in each layer.

### Korean translations

A Korean translation of `docs/requirements/Requirements.md` lives
under `docs/translations/ko/requirements/` (same filename). It is for
human reference only — this file and agent tooling reference the
canonical English path above. Cross-references in any document shall
point at the English path so the citation graph stays single-rooted.
The capability-oriented `docs/specs/**` tree does not yet have a
Korean translation; the prior translation mirrored the four
monolithic spec files that `docs/specs/**` replaced (PTIMER-225) and
was retired along with them rather than left pointing at nothing.
Re-translating the new tree is a distinct, unscheduled follow-up.

### Spec precedence

When code under `ios/` or `android/` disagrees with a spec under
`docs/specs/`, treat it as either a bug or a spec drift, not as a
license to ignore the spec.

1. Follow the Behavior authority order above.
2. If an explicit user decision (tier 1) confirms this is a
   deliberate behavior change, update the spec — through a Spec PR
   per `docs/development/SpecificationWorkflow.md` §10, not by
   editing `docs/specs/**` directly in the Code PR that found the
   drift.
3. Otherwise, change the code to match the spec.

The Protected Areas above carry a stronger form of this rule: a
spec change requires an explicit ticket; do not silently re-derive
behavior from code.

### Naming conventions

- **`*Storing` / `NoOp*` pair** — every persistence target exposes a
  `*Storing` protocol with a real implementation plus a `NoOp*`
  implementation that unit tests use.
- **`*Scheduling`** — same pair pattern for notification or
  live-activity adapters.
- **`Persistent*` prefix** — types that represent a serialized
  snapshot on disk; distinct from runtime state.
- **`*DisplayState` suffix** — transient view-model state struct
  that views consume read-only. Display state is computed, not
  stored. Files holding a single display-state type use the
  singular (`FilmSelectionDisplayState.swift`); files grouping
  several related display-state types use the plural
  (`FilmModeResultDisplayStates.swift`).
- **`*Coordinator` suffix** — types whose responsibility is to own
  the lifecycle of an external surface (Live Activity, dock,
  workspace) and reconcile its state. Coordinators are wiring; they
  do not hold business state. Example:
  `LockScreenTimerCoordinator`.
- **`*Presenter` suffix** — pure-value transforms from domain state
  into display state. Presenters take inputs as parameters (or an
  input struct), produce display-state output, and have no
  lifecycle or async dependency. Example:
  `FilmModeDetailsPresenter`.
- **`*Factory` suffix** — dependency-creation surface for the DI
  boundary. Provides `production()` / `test()` static factories
  that return a `*Dependencies` struct of collaborators. Example:
  `ViewModelDependencyFactory`.
- **Module-prefixed file groups** — when a directory contains
  several files for one structural area, share a common prefix
  (`BottomSheetWorkspace*` for the workspace shell breakdown,
  `ExposureCalculator*` for calculator-scoped types). Files outside
  that directory do not need the prefix.
- **`PTIMER-<n>-` filename prefix** — used only for ticket-scoped
  artifacts that are expected to disappear with the ticket.
  Permanent reference docs drop the prefix on rename.

---

## Suggested Skills Layout

If project-scoped Codex skills are added later, prefer this
structure:

```text
.codex/
  config.toml
  skills/
    README.md
    ios-xcode-build/
      SKILL.md
    swift-testing/
      SKILL.md
    ticket-delivery/
      SKILL.md
    code-review/
      SKILL.md
```

Recommended responsibilities:

- `ios-xcode-build`: build, simulator, scheme, and `xcodebuild`
  conventions
- `swift-testing`: unit test targeting, regression coverage, and
  test commands
- `ticket-delivery`: task-spec execution, scope control, and final
  reporting
- `code-review`: review checklist aligned with `code_review.md`

---

## Review and Delivery Expectations

Implementation output should always include:

1. What changed
2. Files changed
3. Tests run
4. Remaining risks or follow-up items
5. Notes for human review

Review should be done against the exact approved living-spec baseline
the change records (the Spec PR revision, or the relevant `main` spec
content at its recorded baseline commit when no Spec PR is in play) and the delivery scope
captured in the execution-ready task spec — not personal preference
alone.

---

## Commit Message Expectations

When creating or amending commits for this repository:

- follow standard Git subject/body formatting with a short
  imperative summary
- keep body paragraphs wrapped consistently
- release-policy and release-state commits made by ChatGPT must end with
  `Co-Authored-By: ChatGPT <support@openai.com>`
- when recording ticket context at the bottom, use `TICKET-ID Title`
  format
- ticket context lines must use a hanging indent on wrapped lines —
  not flush-left

Example:

```text
Short imperative summary

Body paragraphs wrapped consistently.

PTIMER-102 Extend quantified extrapolation policy for table-profile
           films beyond the current limit
```

---

## Version Bump Policy

App version is tracked in two places that must always match:
`MARKETING_VERSION` in `ios/PTimer.xcodeproj/project.pbxproj` (all
six occurrences) and `versionName` in `android/app/build.gradle.kts`.
`README.md`'s "Current app/development version" line mirrors the
same value.

- **Every PR that changes app or catalog behavior bumps the patch
  version** (`0.7.1` → `0.7.2`), as its own commit on that PR.
  Documentation-only, workflow-only, or other no-behavior-change PRs
  do not bump the version.
- Before bumping, **read the current version directly from
  `project.pbxproj` and `build.gradle.kts`** (not from memory, a
  prior PR description, or `README.md` alone) and bump from that
  verified value.
- Default to a **patch** bump. Only bump **minor** or **major**
  when the user explicitly instructs it in that conversation — do
  not infer a minor/major bump from the size or nature of the
  change.
- `CURRENT_PROJECT_VERSION` (iOS build number) and `versionCode`
  (Android) are separate from the marketing/patch version and are
  not part of this policy — leave them untouched unless a task
  explicitly calls for a build-number bump.
- **Exception:** when preparing an Android release build (bumping
  `versionName`), always bump `versionCode` in
  `android/app/build.gradle.kts` together with it. Leaving
  `versionCode` unchanged causes Play Console to reject the upload,
  delaying release with a resubmission. Before picking the new
  value, check the highest `versionCode` used on any Play Console
  track so far — internal testing, closed testing, and production
  included — and set the new value above that maximum. Checking
  only the Production track is not enough; a higher `versionCode`
  may already exist on another track.

---

## Escalation Triggers

Escalate instead of guessing when:

- the task spec is incomplete
- the task spec conflicts with the approved living specs
  (`docs/requirements/Requirements.md`, `docs/specs/**`)
- Jira or Confluence implies a different behavior
- protected calculation behavior may be affected
- architecture boundaries would need to expand
- the correct test target is unclear

Escalation path:

- Escalate to ChatGPT when product intent, UX direction, or senior
  architecture guidance is unclear or conflicting
- Escalate to Claude Code when execution scope, task sequencing,
  ownership, or verification strategy is unclear **and** Claude
  Code is part of the current pipeline
- In the two-role pipeline (no Claude Code in the chain), escalate
  all execution-scope ambiguity to ChatGPT

When escalating, state:

- what is unclear
- what options exist
- which files or layers are affected
- which option is recommended
