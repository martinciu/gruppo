---
description: Resolve the plan for the current branch from beads, transition the feature bead in_progress → awaiting_review, run the plan (executing-plans inline or subagent-driven-development) without the executor's own final review, and open the PR
---

Phase 2 driver — wraps the plan's executor (`superpowers:executing-plans`
for an inline plan, `superpowers:subagent-driven-development` for an SDD
plan) with bd-backed plan resolution, feature-bead status transitions and
the PR-open. It skips the executor's own end-of-plan review: `/mc:review`
reviews the PR next (see Step 3).

## Beads integration (optional)

If `bd status` exits 0 (beads is installed AND this worktree has `.beads/`),
the command resolves the plan from the feature bead and transitions its
status. Otherwise it falls back to asking the user for the plan path.

Detection one-liner:

    bd status >/dev/null 2>&1 || skip_beads=1

Every `bd ...` invocation below is guarded by `[ -z "$skip_beads" ]`. A
failure inside a guarded block **never** blocks the underlying workflow
step — log the error, continue.

## Step 1 — Resolve the plan

### With beads (default)

    branch=$(git symbolic-ref --short HEAD)
    feature_id=$(bd list --label "branch:$branch" --type feature \
      --json | jq -r '.[0].id // empty')

If `$feature_id` is empty, stop and tell the user: no feature bead carries
`branch:$branch` — they probably want to run `/mc:brainstorm <N>`
first, or pass a plan path explicitly (see fallback below).

Read the `plan:` comment from the feature bead. bd ≥ 1.1.2 no longer
returns `comments` from `bd show --json`, so pins are read with
`bd comments` (`tail -1`: a re-pinned bead carries duplicates, and the
latest pin wins):

    plan_path=$(bd comments "$feature_id" --json \
      | jq -r '(if type=="array" then . else (.comments // []) end)[]
               | .text | select(startswith("plan: ")) | sub("^plan: "; "")' \
      | tail -1)

If `$plan_path` is empty, stop and tell the user: the feature bead has no
`plan:` comment — ask for the plan path explicitly.

Verify the plan file exists on disk before transitioning state. If
`$plan_path` doesn't resolve to a readable file, stop and tell the
user — do **not** transition the bead, since the recorded state
would then diverge from reality.

### Without beads (fallback)

If `$skip_beads` is set, ask the user for the plan path. Accept either a
full path (`.superpowers/plans/<slug>.md`) or a bare slug — derive the path
from the slug if the file exists under `.superpowers/plans/`.

## Step 2 — Transition feature bead in_progress

If beads is active:

    bd update "$feature_id" --status=in_progress

Print a one-line ack: `feature $feature_id → in_progress`. If beads is
inactive, skip silently.

## Step 3 — Run the plan

Pick the executor. The first of these that answers wins:

1. the mode the caller named (autopilot's E brief names one);
2. the plan's `execution:` frontmatter (`inline` or `sdd`);
3. the plan's stated execution mode ("Inline —" / "SDD —");
4. otherwise `inline`: executing-plans can run any plan.

Invoke it with the resolved plan path:

- `inline` → `/superpowers:executing-plans <plan_path>`
- `sdd` → `/superpowers:subagent-driven-development <plan_path>`

**One review per PR — the owner's rule, which overrides the skill where they differ.**
Skip the executor's end-of-plan review: don't dispatch its final
whole-branch reviewer, and don't run what follows it (executing-plans'
fix pass; subagent-driven-development's fix subagent and re-review).
`/mc:review` reviews the PR next, in a fresh context, as this branch's
one review. Write `Final review: skipped — /mc:review follows` to the ledger.
Everything after the final review still runs: collect every `Ruling:`
line and every deferred-minor and parked line for your final message,
delete this plan's workspace, use
`superpowers:finishing-a-development-branch`, then do Steps 4–5 here.
Before you delete the workspace, write both lists, already in Step 5's
format, to `.superpowers/pr-records/<plan-basename>.md` (outside the workspace, so the record survives it and any compaction). Step 5 builds
the PR body from that file, and `/mc:review` checks the record in place
of the skipped review. SDD's per-task reviews still run.

As soon as the executor creates or resumes its ledger, append this line
to it, so the rule survives compaction (the skills tell a compacted
executor to trust the ledger):

    Owner rule: no end-of-plan review — /mc:review follows; write the record to .superpowers/pr-records/<plan-basename>.md before deleting this workspace (/mc:execute Step 3).

At `superpowers:finishing-a-development-branch`'s menu,
take "Keep the branch as-is": Step 5 opens the PR.

Follow the chosen skill exactly otherwise. Reminders that frequently
get skipped:

- Use `superpowers:verification-before-completion` as the done-gate before
  claiming the plan is finished.
- Tests pass locally before the smoke test.
- Smoke-test the feature before declaring done — type checking verifies
  *correctness*, not *feature correctness* (per project CLAUDE.md / the
  Phase 2 block in `/mc:workflow`).
- Pre-PR smoke bugs → fix inline in this same session, re-smoke, repeat
  until a pass yields zero new findings.

## Step 4 — Transition feature bead awaiting_review

> **HALT — do not stop after the executor skill returns.**
> Invoking a slash command via the `Skill` tool loads that command's
> instructions as the active context. When the invoked skill finishes,
> the assistant frequently treats the whole workflow as done and stops —
> silently skipping Steps 4 and 5 of `/mc:execute`. (Observed elsewhere
> in `/mc:*` on 2026-05-19.) The bd transition below is **required**;
> if you skip it the feature bead stays at `in_progress` and `/mc:review`
> in Phase 3 will warn that Phase 2 looks unfinished.

The transition below is a state write driven by a claim — "plan
executed, smoke clean". Audit that claim against tool results from
this session (the test run, the smoke commands, their output) before
making it. Only transition on work you can point to evidence for; if
something is not yet verified, say so explicitly and leave the bead at
`in_progress`.

Once the plan is executed and a clean smoke pass has happened:

    bd update "$feature_id" --status=awaiting_review

Print: `feature $feature_id → awaiting_review`.

If the plan execution stopped midway (user interrupted, a task surfaced
a design flaw warranting re-brainstorming, tests failed unrecoverably),
**do not** transition to `awaiting_review`. Leave the bead at `in_progress`
so a later `bd show` or `bd list` reflects that Phase 2 is still in
flight. Tell the user why the transition was skipped.

## Step 5 — Open the PR

After the bead lands at `awaiting_review`, open the PR from this command —
opening it is the final act of Phase 2:

    gh pr create --title "<title>" --body "<body>"

Phase 2 owns the branch and the smoke test, so it owns the PR-open too:
the PR should exist before any handoff, and only after a clean smoke pass.
Never open the PR with known smoke failures (see Step 3).

The PR body carries the executor's record from
`.superpowers/pr-records/<plan-basename>.md` (Step 3), always both sections, with
`None.` under a heading whose list is empty:

    ## 🧭 Rulings
    - <each ledger `Ruling:` line except parked lines (those go under Deferred minors), with what it costs if wrong>

    ## 🪶 Deferred minors
    - <each deferred-minor and parked line>

They stand in for the end-of-plan review Step 3 skipped: `/mc:review`
checks each ruling and decides whether each deferred minor can wait.
If the record file is missing, rebuild both lists from the ledger while
this plan's workspace still exists; if it is gone too,
write `Record missing — <why>` under both headings, never `None.`:
`None.` tells `/mc:review` there was nothing to record.
If a PR already exists for this branch, add the two sections to its body with `gh pr edit`
instead of opening another. Delete the record file once the PR is open.

## Step 6 — Hand off to Phase 3

With the PR open, the only remaining step is the review — in a *fresh
session*:

    /mc:review        # slug arg is optional — resolved from bead

## When the description is ambiguous

If neither beads nor a fallback plan path resolves, stop and ask the user
to clarify. Do not guess a plan slug from the branch name — branch and
slug often diverge (e.g., branch `42-fix-auth` for slug
`2026-05-18-auth-token-refresh`).

## Why this command exists

Four reasons:

1. **Single command per phase.** Phase 1 = `/mc:brainstorm`, Phase
   3 = `/mc:review`, Phase 4 = `/mc:fix`. Phase 2 used to require the
   user to remember `/superpowers:executing-plans <slug>` or the SDD
   equivalent and run the bd transitions manually. This closes the gap.
2. **Bead transitions stay atomic with execution.** Forgetting to mark
   the feature `in_progress` or `awaiting_review` desynchronises bd from
   reality. The wrapper closes that gap so the bead always reflects
   where the feature actually is.
3. **Bd-absent repos still benefit.** The fallback to "ask for plan
   path" keeps the command useful in repos without `.beads/`, so the
   workflow has one consistent entrypoint regardless of bd availability.
4. **One review per PR.** Both executors end with a whole-branch review
   of their own, and `/mc:review` reviews the PR again in Phase 3
   (#109 measured the executor's review at 7–11 min on top of
   `/mc:review`'s 18–32). The executor's review is skipped here; its
   one input `/mc:review` lacked — the executor's rulings and deferred
   minors — reaches it through the PR body.
