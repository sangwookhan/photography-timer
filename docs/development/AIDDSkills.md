<!-- Copyright © 2026 Sangwook Han -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Skill selection and handoffs

Companion to the [AIDD workflow](AIDDWorkflow.md) · Revision 2

Use the smallest procedure that answers the open question. Skip settled
decisions. The **default** is to perform the stated review when its input
is new. **Conditional** steps apply only to the named risk. **Extract**
means follow the indicated questions or checks manually. Never invoke a
whole skill when its side effects exceed the delegation. A skill name
identifies a reference procedure, not a prerequisite for contributing.

## 1. Use gstack for product and design decisions

The user works with a planning agent in the current chat. Jira can accept a
raw idea at any time. The user selects the problem before investing in
detailed design. Keep questions tied to choices that change the outcome.

| Level and trigger | Procedure and depth | Input, decision, and stopping point |
|---|---|---|
| New or ambiguous Epic | Default · `/office-hours` | Start with the user's own situation and current workaround. Identify who is affected, why it matters, and what success looks like. Stop with a problem statement and demonstrable outcome. |
| Epic to Story candidates | Default · `/plan-ceo-review` | Compare user journeys. Use Scope Reduction to find the first useful slice, Hold Scope for a settled boundary, Selective Expansion for individual additions, and Expansion only for an explicit rethink. Present include/defer/drop choices for the user. |
| Multiple Stories with dependencies | Extract · `/spec` Epic template | List independently testable outcomes, dependencies, sequencing rationale, and measurable completion criteria. Reuse existing issues. Let the user choose priorities before filing anything. |
| Selected Story | Default for gaps · `/office-hours`. Extract `/spec` phases 1–4 when useful | Clarify why, scope and exclusions, inspect the implementation, then review a draft. Produce initial state, action, expected result, boundary and failure examples, and open decisions. Keep implementation proposals separate from Jira's problem statement. |
| New or changed UI | Conditional · `/plan-design-review` | Review the journey and mock alternatives, including empty, error, recovery, and accessibility states. Record the chosen direction and review platform. Preserve the later actual-device approval step. |
| Architecture and detailed design | Conditional · `/plan-eng-review` | Check ownership, dependencies, storage compatibility, side effects, failure paths, tests, and reversibility against existing code. Present important alternatives to the user. Record the selected design and remaining risks. |

**Leave out** gstack's automatic issue filing, spawning, worktree creation,
and shipping. Stop `/spec` at draft review. Its `--no-execute` option still
files an issue. Omit `/autoplan` across human decision points, duplicate
`/review` passes, and browser `/qa` as a substitute for native tests.
Exclude `/gstack-ship` and `/land-and-deploy` from this workflow.
Spec Kit is optional for a specific unresolved analysis question only.

## 2. Hand off from gstack to pstack

Switch when the work changes from deciding **what users should experience**
to deciding **how to implement and prove an approved slice**. Carry forward
the following in the private task spec or links to existing records.

- Story and slice, target platform, selected user path, exclusions, and
  the decision record for significant design choices.
- Exact approved behavior baseline and source revision, acceptance examples,
  failure cases, compatibility requirements, and protected areas.
- Which work is permitted now, how to demonstrate it, and which decisions
  still require human review.

If product behavior is unresolved, allow read-only investigation to
inform the decision. Return to the relevant planning step before changing
the affected behavior. For an already specified bug with a clear
reproduction, go directly to pstack using the merged baseline. The switch
to pstack does **not** authorize unattended work.

## 3. Use pstack for planning and execution

Use `poteto-mode` as a playbook index. In Claude Code its plugin entry
is `/pstack:poteto-mode`. The names in italics below are playbooks.
Names in code are individual skill or principle identifiers. Use just the
relevant steps, with one writer and one outer loop.

| Trigger | Selection | Required result before advancing |
|---|---|---|
| Unknown existing behavior | *Investigation* with `how`. Add `why` for historical intent | Trace the owner, callers, tests, and existing solutions. Separate observed behavior from approved intent. Stop after findings on a read-only assignment. |
| Several slices or dependent PRs | *Multi-phase plan* and `principle-sequence-verifiable-units` | Order the slices. For each technical step, name its check and stop condition. Identify dependencies and rollback points. Stop after planning unless execution is authorized. |
| A change crosses boundaries | `architect` and, for hidden impacts, `blast-radius` | Work out callers, types, state ownership, and affected surfaces. Escalate any change to an approved architectural boundary. |
| A design choice can be measured | Conditional · *Prototype* | Compare alternatives in an authorized isolated experiment. Preserve the observations. Human product preferences stay open for decision. |
| New behavior | *Feature* and `principle-test-behavior-not-implementation` | Trace the data through the smallest end-to-end increment. Exercise the actual target surface, including a failure case. |
| Reproducible defect | *Bug fix*, `principle-fix-root-causes`, and `tdd` where feasible | Capture failure, isolate cause, apply the smallest fix, repeat the same case, and keep the regression test. |
| Structural change only | *Refactoring* | Pin behavior before editing. Keep each step green and compare the resulting artifact with the baseline. |
| Every result | `principle-prove-it-works` and an independent check | Attach actual evidence to the exact candidate. Report inconclusive results and exclusions separately. |
| Interrupted or resumed task | Extract · *Pause safely* and *Session pickup* | Preserve the last good state and pending changes. Reconcile actual files, approvals, previous evidence, and side effects before resuming. |

**Leave out** automatic delegation, `arena`, `swarm`, default multi-model
`interrogate` panels, history rewrites, *Autonomous run*, both *Autopilot*
variants, *Shipping*, *Opening a PR*, and *Worktree cleanup*. In particular,
the upstream *Feature* and *Bug fix* playbooks contain steps outside this
scope. Extract the engineering procedures. Use the repository's authorization
and delivery rules for all writes, Git operations, and publication.

## 4. Enter the Ralph loop

Ralph Orchestrator is the reference outer runner. It starts and ends
sessions. The chosen pstack procedure operates inside a single session.
Keep the objective stable and reconstruct progress from files and Git.
Treat the runner's internal queue as disposable. After changing the base
instructions, restart with the new revision and recheck the delegation.

Keep the first run attended. The operator watches how a fresh session
selects work, handles a failing check, saves evidence, exits, and resumes.
Test the stop control, stale baseline, missing evidence, and restart paths.
Do this again after a material change to the runner or permissions.

**HITL to HOTL requires all applicable checks below.** A missing condition
keeps that work interactive or on hold. Do not infer permission to repair
from permission to verify.

- [ ] A human delegated named independent items, allowed actions
      (analysis, verification, or implementation), platform, paths,
      protected exclusions, and an expiry. Dependencies are satisfied.
- [ ] Each item has a current source and spec baseline, bounded task,
      fixed expected outcomes, runnable checks, and a known recovery point.
- [ ] Prepare a dedicated worktree and branch for each slice under the
      [isolation rules](AIDDWorkflow.md#isolate-each-slice). Confirm one
      writer, an approved existing test environment, and evidence storage
      that survives cleanup. Verify the independent check can read it.
- [ ] Inspect the actual launch command and permissions. Disable permission
      bypass, agent-created worktrees, agent commits, cleanup, remote
      writes, merging, and deployment. Only the outer runner may create
      the slice worktree and commit locally after checks pass. If controls
      cannot be enforced, do not enable unattended writes.
- [ ] Bound iterations, time, retries, and spend. Confirm stop and
      restart behavior. The operator can interrupt without waiting for
      the agent to decide that help is needed.

For the initial trial start with one item, then run more independent
slices in sequence. Limit the batch by time, spend, and the number of
slices the user can review the next morning. There is no fixed item count.
Allow up to 45 minutes per item, 150 minutes overall, and one repair retry
per item. Set an explicit iteration cap and cost ceiling in the delegation.
Aim for slices that finish in one to three iterations. If a dedicated
worktree cannot be prepared, keep that slice attended.

Keep the workflow usable with one provider and at most two active at once.
Use a separate review session when a second provider is unavailable.
Reserve stronger models for ambiguity, design, or risky review. Use a
lighter model for bounded work or log triage, switching at the next
iteration if needed. Use deterministic checks for pass/fail decisions
where possible. Never enable unapproved paid fallback or overage.

| Each iteration | Action |
|---|---|
| Start clean | Launch a fresh agent session with the same base instructions. Read the current plan, approvals, actual diff, and last results. Never depend on prior chat history. |
| Select and execute | Choose one eligible task. Search for existing work, then apply the relevant pstack procedure. A newly discovered requirement becomes a proposal. |
| Check and persist | Capture commands and raw results. Independently compare case identities, exit codes, scope, and expected values. Save the run ID, candidate diff or SHA, decision, and remaining work before ending the session. |
| Advance or stop | The outer runner checks the record, remaining limits, and dependencies. Continue on verified progress. Retry an authorized repair within budget. Stop when the queue is exhausted or a stop condition applies. |

**Return to HITL** for product ambiguity, changed contracts, protected
work outside scope, missing prerequisites, repeated failure, or lack of
progress. Hold that item and its dependents. Continue only independently
authorized work. Stop the whole batch on a permission violation, lost
evidence, common environment failure, exhausted global limit, or operator
stop. Preserve the failed attempt. Report each slice's result, unknowns,
evidence, recovery point, and next human decision. Never auto-accept a
slice. Adjust recurring failure patterns in the instructions, checks,
or environment before widening autonomy.

## 5. Move the procedure to another project

Before transferring the workflow, rehearse both handoffs on one test case.
For example, if it is unclear whether an empty record is valid, stop
after product analysis or read-only investigation. Once that decision is
approved, prepare a failing test and a repair plan within the permitted
scope. With verification-only delegation, the loop can run an existing
test and report the failure. It must leave the implementation unchanged.

Keep the problem-to-slice mapping, decision points, checks, evidence
format, and stop rules portable. Supply the following project-specific
information alongside the plan. Use existing tools and plain files.

| Project input | PTimer example |
|---|---|
| Authority and approvals | Agent manual, approved living spec, review platform, protected areas, actual UI approval |
| Work and review system | Jira keys and links, GitHub Spec and Code PRs, Git and gh access rules |
| Test and recovery environment | Swift package and app-hosted plans, existing Simulator with parallel cloning disabled, Android Gradle checks when authorized, synthetic restore fixtures |
| Runtime and limits | Approved providers and skills, command allowlist, permitted writes, time and spend limits, stop control |
| Durable handoff | Private Markdown plan, evidence directory, baseline and candidate IDs, exported test cases, outstanding decisions |

Test portability with a fresh session that lacks the previous vendor's
account and runner state. It must locate the approved scope, reproduce
a boundary case, distinguish an exclusion from a pass, recover or resume
without duplicate writes, and export the new result for a second transfer.
Keep original assets until the mapping and rerun are verified. A short
event can use a single brief, slice, and evidence folder while retaining
the same delegation and acceptance checks.

### Reference implementations

Review the installed revision before enabling a skill. These links identify
the source versions consulted for this guide. They do not certify a runtime.

- [gstack skills](https://github.com/garrytan/gstack/blob/814dd5a49c6e515d22c3c9a48a0acb37d05a4ad0/docs/skills.md)
  and [spec phases and Epic template](https://github.com/garrytan/gstack/blob/814dd5a49c6e515d22c3c9a48a0acb37d05a4ad0/spec/SKILL.md)
- [pstack skills](https://github.com/cursor/plugins/blob/6e5454d3122958dd6a90e7299668a37cf2440ec3/pstack/README.md)
  and [playbooks](https://github.com/cursor/plugins/tree/6e5454d3122958dd6a90e7299668a37cf2440ec3/pstack/skills/poteto-mode/playbooks)
- [Ralph Orchestrator runner](https://github.com/mikeyobrien/ralph-orchestrator/blob/a253cd1bd6fc80d02df51ff1fcfc86fc875967fb/crates/ralph-cli/src/loop_runner.rs)
  and [backend defaults](https://github.com/mikeyobrien/ralph-orchestrator/blob/a253cd1bd6fc80d02df51ff1fcfc86fc875967fb/crates/ralph-adapters/src/cli_backend.rs)
