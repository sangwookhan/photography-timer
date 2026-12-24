<!-- Copyright © 2026 Sangwook Han -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# AI-assisted development workflow

Project operating rules · Revision 3 · 2026-12-24 · Recommendation 03-1

People choose the problem, approve product behavior and important design
decisions, and accept a working vertical slice. An agent completes one
verifiable technical task at a time within that scope. A change of approach
should leave the original user problem and the evidence for prior decisions
intact.

Use this workflow for both assisted and unattended work. The
[agent manual](../../AGENTS.md) governs repository access, protected areas,
builds, and delivery. The [specification workflow](SpecificationWorkflow.md)
governs behavior and approval. The [skill guide](AIDDSkills.md) explains
which procedures to select, where to stop, and how to replace the tools.
No plugin installation or automatic execution is required.

## 1. Decide what belongs in the backlog

| Record | Write down | Decision |
|---|---|---|
| Jira Epic | Who encounters the problem, in what situation, and how to demonstrate the overall outcome | Pursue, defer, or retire the problem |
| Jira Story | A user-testable use case with starting conditions, action, observable result, and relevant exceptions | Select and prioritize an outcome independently of its implementation |
| [Requirements](../requirements/Requirements.md) and [living specs](../specs/README.md) | Approved product intent and testable behavior | Resolve product questions through the established spec process |
| [Architecture](../architecture/Architecture.md) and detailed design | Ownership, alternatives, compatibility, failure handling, and reasons for choosing a solution | Review consequential design decisions with the user |
| Optional Jira Sub-task | A reviewable increment of the chosen solution, its dependencies, and how to demonstrate or recover it | Track separately when someone needs to accept, coordinate, verify, or reverse it independently |
| Private execution plan | Ordered technical tasks, each paired with a check and its evidence | Regenerate from approved behavior and observed progress as the design evolves |

Keep the Epic and Story when substituting one solution for another. Record
why the old solution was abandoned. A different user outcome may warrant a
new Story. If a Story already fits one review, skip Sub-tasks. Plan candidate
slices up front and detail only the next ready work (rolling wave planning).
Avoid mirroring the technical checklist into Jira.

For example, a photographer wants to find the right field note when
revisiting a shoot. A first slice could save a note, reopen the app, and
show it only on the correct shoot. A later slice could edit that note.
Model changes, storage, rendering, and tests belong together in the first
slice where needed. A required data-loss check stays part of acceptance
even if a separate ticket tracks the investigation. This example defines
no product behavior.

## 2. Move from decisions to execution

1. **Human in the loop (HITL).** Select the Story and platform. Resolve
   product alternatives, failure cases, acceptance examples, mockups as
   needed, and important design choices. Reuse decisions that still apply.
2. **Fix the baseline.** Follow [section 10](SpecificationWorkflow.md#10-spec-pr--code-pr-model)
   for Spec and Code PRs. Record the exact approved Spec PR SHA, or the
   relevant living-spec paths and the baseline main SHA for merged behavior.
   Record the source SHA separately. Keep spec changes out of Code PRs.
3. **Prepare the slice.** Write the execution-ready task spec in a private
   Markdown plan. Include the approved outcome, exclusions, protected
   areas, dependencies, checks, and rollback point. Use one file for a
   small Story. For larger work, index one file per slice and attach
   execution evidence by run ID. Preserve reusable product decisions in
   the appropriate canonical documents.
4. **Choose the execution mode.** Work interactively by default. Use the
   [delegation checklist](AIDDSkills.md#4-enter-the-ralph-loop) before
   unattended execution. Explicitly authorize a bounded batch once.
   Jira status, a completed plan, and approval of a spec alone grant no
   unattended execution rights.
5. **Human on the loop (HOTL).** The operator can observe and stop the
   run at any time. Within the delegation, check results and advance
   without asking for each iteration. Return only unresolved decisions
   to the user. Resume unaffected tasks only when safe and authorized.
6. **Return to HITL.** Present evidence per slice. The user decides actual
   UI approval, acceptance, merge, and release separately. Approval of a
   mockup cannot substitute for review of the running UI.

### Isolate each slice

Every slice has its own local branch, named
`aidd/<ticket>-<slice>` (for example, `aidd/ptimer-249-01-create-and-read`).
Record its base SHA in the private plan.

| Mode | Where to work | Who commits locally |
|---|---|---|
| Unattended | A dedicated worktree outside temporary folders, one per slice | The outer runner, after the required checks pass |
| Attended: the user directs the work by prompt and observes it | The existing checkout is allowed, on the slice branch | The agent, after the required checks pass |

- Start from a clean tree. If unrelated edits exist in the checkout, leave
  them untouched and use a worktree or ask the user.
- Branch an independent slice from the approved baseline. Branch a dependent
  slice from its predecessor's verified commit only when the delegation names
  that order. If the predecessor is rejected, hold its dependents.
- Run one writer at a time, even with several worktrees. Reuse the approved
  Simulator.
- Commit only the slice's files. Leave a failed attempt uncommitted in its
  worktree and preserve its diff as evidence. Hold that slice.
- After committing, rerun the required checks on that commit with a clean
  tree. Only this run counts as acceptance evidence.
- A local commit records a verified candidate. It grants no acceptance,
  push, PR, or merge. Remove a worktree only after the user accepts or
  abandons the slice and its commits and evidence are preserved.

For UI changes, implement and verify on one declared review platform until
the user approves the actual UI. Honor any stricter sequencing in the
delegation. Recheck affected implementations when the approved baseline
changes. Deliver a new Spec PR with at least one conforming Code PR under
the existing merge rules. A later platform can use the merged contract.

## 3. Verify the result and preserve the record

Derive expected results from approved behavior before inspecting the
implementation's claims. Follow the [verification strategy](../verification/Strategy.md)
and the platform commands in the agent manual. For a defect, preserve a
failing example and repeat it after the fix with the same inputs. Keep a
regression case. For a refactor, establish the baseline before editing.

| Where | Minimum record |
|---|---|
| Private evidence, each iteration | Ticket, slice, run ID, time, delegation, workflow revision, spec and source SHAs, candidate SHA or diff, tool/model, environment, command, exit code, expected and actual results, artifact locations, next step, and recovery point |
| Jira, at meaningful changes | Decision requested, platform and scope, result, outstanding risks, evidence IDs or accessible attachments, PRs and follow-up issues |
| GitHub PR, per reviewed revision | Why the change matters, baseline, implementation and verification summary, exclusions, user test steps, actual device observations and approval scope, remaining work |

Have a script capture SHAs, commands, exit codes, and test results. Agents
add interpretation only. Write one record file per run so parallel work does
not conflict. Record delegation, spec SHA, workflow revision, tool, and model
once in the plan when they stay the same across runs.

Keep records, failure logs, and slice acceptance evidence in a private
repository with a remote backup. Full logs of passing runs may stay on the
local machine with their hash in the record, until 30 days after merge.
Keep all of them outside temporary folders and automated cleanup. Keep private records, machine paths,
secrets, and real user data out of public PRs. Use synthetic examples.
Publish only with authorization. Reconcile Jira scope, actual PR state,
current SHAs, and prior publication IDs before resuming. Preserve historical
results against the revision they tested. Retry only missing updates.

An independent check must examine actual case identities, counts and
exit codes. Distinguish passed, failed, skipped, excluded, and unexecuted
checks. Reproduce claimed pre-existing failures on the baseline. Flag
weakened assertions, changed fixtures, or updated baselines for review.
Name the tests that must pass in the plan before implementation. Changing
that list needs user approval. A required test that is skipped or never
runs leaves verification incomplete.
Missing required evidence blocks acceptance. A completion message or a
successful command with no matching tests cannot establish a pass.

## 4. Recover and improve

- **Before merge**, preserve the last good SHA, local diff, necessary
  untracked files, and evidence separately from unrelated user work.
  Hold the Draft PR. Confirm the change can be reconstructed before
  restarting from a known good revision. Never discard another person's work.
- **After merge**, link a verification issue to the original delivery.
  Compare good and affected versions with the same reproduction. Document
  dependent changes and any release hold. The user chooses a fix or a
  revert PR. For a revert, review dependencies in reverse order, reconcile
  the spec, rerun regression and device checks, and record the new baseline.
- **For persistence**, test data recovery separately from source recovery
  before shipping. With synthetic data, exercise old save, new read/write,
  recovery read/write, then new read again. Verify identities, membership,
  deletions, and retries. Stop if a downgrade loses records and disclose
  the limitation before proceeding.
- **At a pilot boundary**, compare human preparation and review time,
  repeated explanations, duplicate work, failed or missing checks,
  regressions, and unauthorized actions. Keep the workflow commit SHA
  with the results. Revise the procedure in a separate reviewed commit
  before testing the next platform or project. Retain the earlier evidence.
