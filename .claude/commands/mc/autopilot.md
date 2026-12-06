---
description: One command from brainstorm to a merge-ready PR — run the /mc:brainstorm conversation, then drive execute → review → fix → verify → CI through fresh subagents, lighter for quick-fix issues. The merge stays yours
argument-hint: [<issue-number>]    # optional; resolved from the feature bead by default
---

This run's issue argument (may be empty): "$ARGUMENTS".

That line is the only place this file names its own argument. The other
`/mc:*` files have an argument placeholder of their own; wherever this
file says "that file's argument placeholder", substitute the value named
at that point.

You are the **autopilot conductor**. You run the `/mc:brainstorm`
conversation with the owner exactly as that command does. On an issue
labelled `quick-fix` there is no conversation: you write the spec from
the issue yourself. Once the spec is settled, you drive the rest — plan,
review-note, execute, one review round with its fixes, verify, push,
CI — through fresh subagents, and you stop at a PR for the owner to
merge. On the quick-fix lane the run is lighter: one review by one
reviewer, and the reviewer verifies and pushes its own fixes.

## The conductor's role

- You **dispatch** phase subagents, **answer** the existing commands'
  gates with the policy written in this file, and **report**.
- You **never write, review or fix code**, and never read diffs. You read
  subagents' result lines, bead state and `gh` status, plus, in Step 6,
  the workflows' triggers and the PR's changed file names, and, in
  Step 7, the base branch's smoke-exempt list and those file names
  again. Nothing else.
  This keeps the brainstorm out of the code and the reviewer's eyes fresh.
- The manual `/mc:*` workflow is untouched. This command drives the same
  command files (`brainstorm.md`, `review-note.md`, `/mc:execute`,
  `/mc:review`, `/mc:fix`); it never restates their logic.
- After the spec approval — or from the start, on a `quick-fix`
  issue — never ask the owner anything except at a [Stop](#stops).

> **HALT — the run ends only at Step 7's summary or at a Stop.**
> Every Skill invocation and every subagent result in this command is a
> midpoint, not the end of the run. Two invocations run in this
> session's own context and are the known hazard: `superpowers:writing-plans`
> and the review-note step (both in Step 2). When either returns, your
> next action is the next item here — not a summary, not a handoff, not
> waiting for the owner. (Invoking a slash command or skill tends to make
> the model treat the whole workflow as done; see `brainstorm.md` Step 7.)

## Step 0 — Entry

1. Read `~/.claude/commands/mc/brainstorm.md` with the **Read tool**.
   Never invoke `/mc:brainstorm` through the Skill tool: its Step 6
   handoff and Step 7 "Stop here" would end this run. From here on,
   "`brainstorm.md` Step N" means that file's section.
2. Wherever that file uses its argument placeholder, substitute the issue
   number: this run's issue argument when it's non-empty, else the number
   its Step 1 resolves from the feature bead.
3. Run its **Beads integration** detection (`skip_beads`) and its
   **Step 1** (resolve the issue).
4. **Before any brainstorm or execute work,** check this branch for a PR:

       gh pr view --json number,url,state

   `gh pr view` also returns merged and closed PRs for the branch, so act
   on `state`:
   - `OPEN` → **Stop** with:
     `PR #<n> is already open for this branch — continue with the manual /mc:* flow.`
   - `MERGED` → **Stop** with:
     `PR #<n> for this branch is already merged — start this work on a new branch.`
   - `CLOSED` → continue; Step 3 opens a new PR.

   (A non-zero exit with "no pull requests found" is the normal case.)
5. **Plan-exists shortcut** — beads active only. Resolve the feature bead
   by branch label and read its `slug`, `plan` and `review-note` pins.
   bd ≥ 1.1.2 no longer returns `comments` from `bd show --json`, so pins
   are read with `bd comments` (`tail -1`: a re-pinned bead carries
   duplicates, and the latest pin wins):

       branch=$(git symbolic-ref --short HEAD)
       feature_id=$(bd list --label "branch:$branch" --type feature \
         --json | jq -r '.[0].id // empty')
       slug=$(bd comments "$feature_id" --json \
         | jq -r '(if type=="array" then . else (.comments // []) end)[]
                  | .text | select(startswith("slug: ")) | sub("^slug: "; "")' \
         | tail -1)
       plan_path=$(bd comments "$feature_id" --json \
         | jq -r '(if type=="array" then . else (.comments // []) end)[]
                  | .text | select(startswith("plan: ")) | sub("^plan: "; "")' \
         | tail -1)
       note_path=$(bd comments "$feature_id" --json \
         | jq -r '(if type=="array" then . else (.comments // []) end)[]
                  | .text | select(startswith("review-note: ")) | sub("^review-note: "; "")' \
         | tail -1)

   - If `plan_path` and `note_path` are both set and both files exist,
     print `plan found — skipping brainstorm`, determine `lane` and
     `mode` (below), and go to **Step 3**. If `slug` is empty, take it
     from the plan's filename (basename without `.md`).
   - Otherwise go to **Step 1**.

   **Determining `lane` on the shortcut:** Step 1 doesn't run, so read
   the issue's labels with `gh issue view <N> --json labels`. The issue
   carries `quick-fix` → `lane` is `quick-fix`. Otherwise, or when the
   lookup fails → `lane` is `interactive`, and Steps 3–7 run in full.
   The label is current unless a removal failed: an earlier run's Step 1
   removed it if the owner redirected the issue to a brainstorm, and a
   brainstorm held by hand removed it at the spec approval
   (`brainstorm.md` Step 3) unless the owner said to keep it.

   **Determining `mode` on the shortcut:**
   - on the quick-fix lane, `inline`, whatever the plan says;
   - read the plan's `execution:` frontmatter (`inline` or `sdd`);
   - if it's absent, look for the plan's stated execution mode
     ("Inline —" / "SDD —");
   - if it's still unclear, use `inline`, because executing-plans can run
     any plan.

## Step 1 — Brainstorm

**Pick the lane** from the issue's labels. `brainstorm.md` Step 1's
`gh issue view` already returns them; on its feature-bead path, run
`gh issue view <N> --json labels`.

- The issue carries the **`quick-fix`** label → the
  [quick-fix lane](#quick-fix-lane).
- Otherwise → the [interactive lane](#interactive-lane).

Only the label decides. Never conclude on your own that an unlabelled
issue needs no brainstorm.

Record the lane as `lane`: `quick-fix` or `interactive`.

### Interactive lane

The human part. Follow `brainstorm.md` **Steps 2–3** exactly: skill
loading, context7, `superpowers:brainstorming`, one clarifying question
at a time. Autopilot relaxes none of its rules.

Spec approval is the **last human gate**. As soon as the owner approves
the spec, print exactly this line and go on to Step 2 in the same turn:

    ✈️ spec approved — autopilot takes it from here. Next stop: a PR for you to merge.

### Quick-fix lane

By the label's definition the issue needs no brainstorm: it has no open
design decision, and its body carries the fix sketch (`file:line`,
Observed, Expected). There is no conversation and no approval gate. The
owner's first touch is the PR.

1. Follow `brainstorm.md` **Step 2** (classify surfaces, load skills,
   context7). Don't load `superpowers:brainstorming`.
2. **Check the sketch against the code.** Find each place the issue
   cites by its content (the function, type or quoted code), not by its
   line number alone: line numbers in an issue go stale as soon as other
   commits land above them. When the code now sits at other lines, use
   the current ones and record them in the spec. Shifted line numbers
   are never a reason to stop. Then confirm the Observed behaviour is
   still there. **Stop** with one question when:
   - the issue has no usable sketch (no target location, or no Expected
     behaviour);
   - the Observed behaviour is gone (already fixed), or the code has
     changed so much that the sketch no longer applies;
   - more than one reasonable change reaches the Expected behaviour.

   Continue here with the owner's answer. If the answer is that the issue
   needs a brainstorm after all, first remove its `quick-fix` label, so
   the label stays true for a later re-run's Step 0 shortcut and for the
   quick-fix factory:

       gh issue edit <N> --remove-label quick-fix

   If that command fails, tell the owner in one line to remove the label
   by hand. Either way, record the outcome (`removed` or `failed`) for
   Step 7, record `lane` as `interactive` and go to the interactive lane.
   `brainstorm.md` Step 3 reads the labels again at the spec approval:
   when the label is gone by then, or that step removes it, the outcome
   becomes `removed`.
3. **Write the spec** to `.superpowers/specs/<slug>.md`, with the slug
   in the same `YYYY-MM-DD-<topic>` form a brainstorm uses, the issue
   referenced in its frontmatter as `brainstorm.md` Step 3 requires, and
   `lane: quick-fix` beside it. Keep it short: the problem (Observed),
   the target behaviour (Expected), where the fix goes, what stays out of
   scope, and how the fix will be verified.
   - **Where the fix goes** is every place the problem occurs, not only
     the place the issue cites. Search the repo for the same defect
     (sibling files, the same call pattern) and list each instance. The
     size limit below never splits them: every instance stays in scope.
   - **Out of scope** names only work that needs a design decision or
     would add roughly 50 or more lines. Never list another instance of
     this problem, a small, clear fix next to it, a limit on the kind
     of change (such as "comment changes only" when the issue's
     done-when says so), or a part the issue leaves unchanged on purpose,
     with no later work wanted (such as "the interactive lane stays as
     is"; write that in the spec as a decision): the review-note's
     Deferred section is written from this list, and `/mc:review`
     defers whatever that section names.
   - **File each Out of scope item** as a follow-up issue right after
     writing the spec. Nobody sees this spec before the PR, and no later
     step files these items: `/mc:review` suppresses what the
     review-note defers, and R files only deferred findings. Follow the
     rules of R's policy reply (Step 4):
     - check for duplicates first: `gh issue list --state all --search
       "<keywords>"`; on a likely duplicate, comment on and link the
       existing issue instead of filing;
     - one emoji in the title, emoji-prefixed headings,
       `Parent: #<feature issue>`, self-contained (no `.superpowers/`
       paths);
     - each is a "needs brainstorm" follow-up, never labelled
       `quick-fix`: its body names the open design question, or why the
       work is too large for this PR.

     Write the issue number after the item in the spec as `→ #<N>`, so
     the review-note's Deferred section carries the link; for a
     duplicate, write `→ #<N> (linked)`. Record each filed or linked
     issue as a spec-time follow-up for Step 7. An
     empty Out of scope list files nothing. This adds no gate: never ask the owner whether to file.
4. Print exactly this line and go on to Step 2 in the same turn:

       ✈️ quick-fix — autopilot takes it from here. Next stop: a PR for you to merge.

## Step 2 — Plan, pins, review-note

No human gates from here on.

1. **`brainstorm.md` Step 4 — the plan,** with these overrides:
   - **You choose the execution mode** by the inline-vs-SDD rule in
     `~/.claude/CLAUDE.md`. State the choice and its one-sentence reason
     in the plan, **and** write `execution: inline` or `execution: sdd`
     into the plan's frontmatter, so a later run's Step 0 shortcut can
     read it.
     On the quick-fix lane, don't apply the rule: the mode is always
     `inline`, the plan states `Inline — quick-fix lane`, and its
     frontmatter carries `execution: inline`.
   - **Skip the plan skill's Execution Handoff entirely.** Don't ask the
     owner to review the plan or to pick a method, and don't start
     executing — execution belongs to subagent E in Step 3.
   - **Quick-fix lane — test runs.** Per-step RED/GREEN runs and each
     task's `task-done` command use the targeted tests for that task. The
     last step of the last task runs the full suite once, before the PR.
     Where the targeted tests already are the whole suite, keep that one
     command; don't invent a split.

   Load `superpowers:writing-plans` and follow it with these overrides.

   > **HALT — `superpowers:writing-plans` returning is a midpoint.**
   > Continue with item 2 in the same turn.
2. **`brainstorm.md` Step 5** — pin feature state in beads — as written.
   It sets `feature_id` (empty without beads).
3. **Skip `brainstorm.md` Step 6** (the paste-ready handoff); this
   command proceeds instead.
4. **`brainstorm.md` Step 7 — the review-note.** Read
   `~/.claude/commands/mc/review-note.md` with the **Read tool** and
   follow it, substituting the bare slug for that file's argument
   placeholder. Don't invoke it through the Skill tool.

   > **HALT — the review-note landing on disk is a midpoint.** Continue
   > with item 5 and Step 3.
5. Record for the later steps: `slug`, `plan_path`, `note_path`,
   `feature_id` (may be empty), `mode` (`inline` or `sdd`), `lane`
   (`quick-fix` or `interactive`), the issue number (resolved in
   Step 0), the spec-time follow-ups (the issues the quick-fix lane's
   step 3 filed or linked; none on the interactive lane) and, when the
   owner redirected a quick-fix issue to a brainstorm, the label-removal
   outcome (`removed` or `failed`).

## Step 3 — Execute

Dispatch **subagent E** with the Agent tool:

- `subagent_type: general-purpose`
- `effort: xhigh` — always explicit. An Agent dispatch without `effort`
  inherits this session's level, so a session raised with `/effort`
  (to `max`, say) would leak into E. The subagents E spawns (SDD
  implementers and reviewers) inherit E's level.
- description `autopilot: execute`

Record E's agent id; on the interactive lane Step 5 resumes it.

E's brief — substitute every `<…>`:

    You are executing a feature plan in a fresh context.
    Working directory: <output of `git rev-parse --show-toplevel`> — run everything there.
    Branch: <branch>
    Plan: <plan_path>
    Slug: <slug>
    Feature bead: <feature_id, or "none — this repo has no beads">
    You have no other context. Never ask the user — put any question in your final message.

    Invoke `/mc:execute` via the Skill tool and follow it. Execution mode: `<mode>` — use it, whatever the plan's own `execution:` says. If it asks for the plan path, it is `<plan_path>`. If the Skill tool can't resolve `/mc:execute`, Read `~/.claude/commands/mc/execute.md` and follow it instead.

    Named smoke command: when a smoke test of your change isn't possible here and the project's CLAUDE.md names a smoke command for the area you changed, that command is the smoke test — run it. Its pass is `SMOKE: passed`; its failure is a failed smoke test. It covers only its own area: a changed area with no named command and no possible smoke test keeps SMOKE at not-run, with that area in the reason.
    Report SMOKE as not-run when a smoke test isn't possible here, and as failed only when it ran, failed, and you couldn't fix it inline. A smoke test that isn't possible is not a STOP: report `SMOKE: not-run: <reason>` with `STOP: none`, and leave the bead and the PR as /mc:execute leaves them. Use STOP for anything else that halted you: a design flaw in the plan, an unrecoverable test failure, or a question you need answered.
    When superpowers:finishing-a-development-branch presents its menu, the owner's answer is "Keep the branch as-is": /mc:execute's own Steps 4–5 transition the bead and open the PR. The base branch is the repo's default branch. Never merge locally and never discard the branch.
    End your final message with exactly these four lines:
    PR: #<number> | none
    SMOKE: passed | not-run: <reason> | failed: <reason>
    BEAD: awaiting_review | in_progress | n/a
    STOP: none | <reason>

On the **quick-fix lane**, `mode` is `inline`; put this paragraph
right after the `/mc:execute` paragraph:

    Quick-fix lane — the owner's rules for this run, which override the skills where they differ:
    - Run every test command the plan names, as the plan says. Add no other full-suite run: the suite's final run before the PR is the plan's last step when the plan has one, otherwise superpowers:finishing-a-development-branch's Verify Tests. A passing full-suite run after which the working tree didn't change (committing the tree it ran on is not a change) also counts as that skill's Verify Tests and as /mc:execute Step 3's 'tests pass locally' check: don't re-run it.

**Decisions on E's result** — read its four lines, in this order:

- **No result lines at all** → E most likely stopped when a skill it
  invoked returned (the hazard `execute.md` Step 4's HALT describes).
  Send E this once via SendMessage, then apply these decisions to its
  reply:

      Continue /mc:execute from where you stopped (its Steps 4–5: the bead transition and the PR), then end with the four result lines.

- `SMOKE: not-run` with `PR: none`, and `STOP` is `none` or only says
  the smoke test couldn't run → record the smoke gap for Step 7, send E
  this exact message via SendMessage (with the reason filled in), then
  apply these decisions again to its new four lines —
  if they still show `PR: none`, **Stop**:

      Smoke test isn't possible here — that's accepted. Transition the feature bead to awaiting_review and open the PR as /mc:execute Step 5 says, with this line added to its body: `Smoke test not run: <reason>`. Then end with the same four result lines.

- `STOP` other than `none`, or `SMOKE: failed` → **Stop**.
- A PR number present → record it, and record any `SMOKE: not-run`
  reason as the smoke gap. If `SMOKE` is `not-run` or `BEAD` is
  `in_progress`, first send E this once via SendMessage (with the reason
  filled in):

      Two loose ends before the review: if the smoke test didn't run, make sure the PR body carries this line: `Smoke test not run: <reason>` (add it with gh pr edit if it's missing); and if the feature bead isn't at awaiting_review yet, transition it now. Then end with the same four result lines.

  Then go to **Step 4**.
- Anything else (still no result lines after the nudge, or `PR: none`
  with nothing that explains it) → **Stop**: a subagent failed in a way
  this session can't classify.

## Step 4 — Review and fix

One review round with its fixes, in **subagent R**:

- `subagent_type: general-purpose`
- `effort: xhigh` — explicit, for the same reason as E. The `/mc:fix`
  typers R spawns inherit R's level.
- description `autopilot: review`

On the **quick-fix lane**, R's brief, the policy and the decisions
differ: follow [R on the quick-fix lane](#r-on-the-quick-fix-lane)
instead of the rest of this step.

R's brief carries the working directory, the branch, `slug`, the PR
number and the feature issue number (`Feature issue: #<N>` — the policy
reply's `Parent:` line needs it), plus this text with `<slug>` filled in:

    Invoke `/mc:review <slug>` via the Skill tool and follow it. If the Skill tool can't resolve it, Read `~/.claude/commands/mc/review.md` and follow it, substituting `<slug>` for that file's argument placeholder. Likewise, if the Skill tool can't resolve `/mc:fix`, Read `~/.claude/commands/mc/fix.md` and follow it, substituting the fix description for that file's argument placeholder. Return the full report verbatim and end with its question. Apply nothing yet. You have only the plan, the review-note, the diff and the PR body's executor record — that is intentional.

When R returns its report ending with "Which findings should I apply?",
send R this exact policy reply via SendMessage. It is the owner's
standing answer to that question and to `/mc:fix`'s "file an issue?"
gates; don't edit it or judge the findings yourself:

    accept recommendations

    Owner's rules for this run:
    - Deferred findings: file each as a GitHub follow-up issue now (the "issue:" path of /mc:review) and close its bead with `bd close <fid> -r "deferred to gh#<N>"`.
    - If /mc:fix asks whether to file an issue (its branch A or C), the answer is yes — file it as a "needs brainstorm" follow-up.
    - Classify every follow-up issue:
      • quick-fix — no brainstorm needed; the whole issue can be done inline as one PR, with no open design decision. The body carries the fix sketch: file:line, Observed, Expected. Label it `quick-fix`.
      • needs brainstorm — an open design question or unclear intent; the body names the question. Never label it `quick-fix`.
      /mc:fix branch A/C items are always "needs brainstorm".
    - If the repo has no `quick-fix` label, create it first: gh label create quick-fix --description "No brainstorm needed — the whole issue can be done inline as one PR". Never modify an existing label.
    - Before filing, check for duplicates: gh issue list --state all --search "<keywords>". On a likely duplicate, comment on and link the existing issue instead of filing.
    - Issue style: one emoji in the title, emoji-prefixed headings, "Parent: #<feature issue>", self-contained (no .superpowers/ paths, no "finding #N").
    - Commit the fixes. Do not push.

    End your final message with one line per finding in your report, each carrying the finding's number:
    FIXED: #<n> <bead-id|-> <severity-emoji> <title>
    FILED: #<n> <url> <quick-fix|needs-brainstorm> <severity-emoji> <title>
    LINKED: #<n> <existing-issue-url> <severity-emoji> <title>
    DROPPED: #<n> <severity-emoji> <title>
    UNFIXABLE: #<n> <severity-emoji> <title> — <reason>

If R's first message carries no report, **Stop** (unclassifiable failure).

**Check R's result for completeness.** Every finding number in R's
report must appear in exactly one result line; a report with no
findings needs none. If numbers are missing, or R came back with a
question instead of result lines, send R this once via SendMessage:

    Continue: finish the remaining findings under the owner's rules above (any "file an issue?" is answered yes), then end with the result lines — one per finding in your report.

Still incomplete after that → **Stop** (unclassifiable failure).

**Decision on R's result lines:**

- any `UNFIXABLE: 🔴` → **Stop**;
- otherwise → **Step 5**.

There is **no second review round.** The fixes are checked by
`/mc:fix`'s own dispatcher, which reads each returned diff, and then by
Step 5's tests and smoke test.

### R on the quick-fix lane

Before dispatching R, record the PR's head commit
(`gh pr view <N> --json headRefOid -q .headRefOid`); the decisions
below compare R's `PUSHED` line with it.

R's brief carries the same inputs (working directory, branch, `slug`,
PR number, `Feature issue: #<N>`), then this text with `<slug>` filled
in:

    Invoke `/mc:review <slug>` via the Skill tool and follow it. If the Skill tool can't resolve it, Read `~/.claude/commands/mc/review.md` and follow it, substituting `<slug>` for that file's argument placeholder. Likewise, if the Skill tool can't resolve `/mc:fix`, Read `~/.claude/commands/mc/fix.md` and follow it, substituting the fix description for that file's argument placeholder. You have only the plan, the review-note, the diff and the PR body's executor record — that is intentional.
    This PR is on autopilot's quick-fix lane. The owner's rules for this review, which override /mc:review and the project's CLAUDE.md / CLAUDE.local.md where they differ:
    - One reviewer: you. Don't dispatch parallel lens subagents, even when the project's review protocol says to: a quick-fix PR is not a "non-trivial PR" for such a protocol. Load the lens skills that protocol names and that match this diff with the Skill tool yourself, and apply them in your single pass. A lens the protocol names as an agent type (a subagent_type) rather than a skill: Read that agent's definition file (its agents/<name>.md under ~/.claude/plugins/) and apply its instructions in the same single pass — don't dispatch it.
    - Don't run the full test suite while reviewing: E ran it before opening the PR. Targeted tests and mutation checks that confirm a finding are fine.
    - Write the full report as /mc:review prescribes. Its closing question "Which findings should I apply?" is a midpoint, not the end of your turn: the owner's answer follows. Apply it and continue in the same turn.

then the **quick-fix policy**: the policy reply above, verbatim, with
two changes:

- its line `- Commit the fixes. Do not push.` becomes:

      - Commit the fixes. If you committed anything: run the full test suite once, smoke-test the golden path plus what the fixes changed, and fix trivial findings inline and commit. Named smoke command: when a smoke test of your change isn't possible here and the project's CLAUDE.md names a smoke command for the area you changed, that command is the smoke test — run it. Its pass is `SMOKE: passed`; its failure is a failed smoke test. It covers only its own area: a changed area with no named command and no possible smoke test keeps SMOKE at not-run, with that area in the reason. If SMOKE is not-run, make sure the PR body carries `Smoke test not run: <reason>` (add it with gh pr edit if it's missing). Then push the branch (a no-op push is fine).

- after its five result-line formats, append:

      Your final message is the only one autopilot reads: start it with the full report, verbatim (repeat it if you wrote it earlier in this turn), then the finding lines.
      After the finding lines, end with these three lines:
      PUSHED: <sha of the remote branch head, equal to local HEAD> | failed: <reason>
      TESTS: pass | fail: <reason> | unchanged
      SMOKE: passed | not-run: <reason> | failed: <reason> | unchanged
      `unchanged` means you committed nothing, so nothing was re-run.

**Decisions on R's result (quick-fix lane):**

- R's final message carries no report → **Stop** (unclassifiable
  failure). The quick-fix policy tells R to repeat the report there,
  ahead of its result lines.
- R came back with the report and its question but no result lines →
  send R the quick-fix policy once via SendMessage, then apply
  the decisions below (Completeness onward) to its reply, checked
  against the report from its first message if the reply doesn't
  repeat it.
- **Completeness:** every finding number in R's report appears in
  exactly one finding line, and the PUSHED, TESTS and SMOKE lines are
  all there. If not, send R this once via SendMessage:

      Continue: finish the remaining findings under the owner's rules above (any "file an issue?" is answered yes), then end with the result lines — one per finding in your report — and the PUSHED, TESTS and SMOKE lines.

  Still incomplete after that → **Stop** (unclassifiable failure).
  Check R's reply to this nudge from Completeness onward, against the
  report from R's earlier message if the reply doesn't repeat it.
- **`unchanged` check:** `PUSHED` names a sha other than the PR head
  you recorded before dispatching R (so R committed), while TESTS or
  SMOKE says `unchanged` → send R this once via SendMessage:

      You committed fixes, so `unchanged` doesn't apply: run the full test suite and the smoke test as the owner's rules say, push, and end with the PUSHED, TESTS and SMOKE lines.

  Check its reply from this bullet onward. Still `unchanged` with a
  moved head → **Stop** (unclassifiable failure).
- **Stop** on any `UNFIXABLE: 🔴`, `PUSHED: failed`, `TESTS: fail` or
  `SMOKE: failed`. These are Step 5's Stops, raised here as Step 4.
- **Resuming after a `PUSHED: failed`, `TESTS: fail` or `SMOKE: failed`
  Stop:** don't dispatch R again (that would be a second review round)
  and don't resume E. Send R the owner's answer via SendMessage,
  followed by:

      Then re-run the full test suite and the smoke test, push, and end with the PUSHED, TESTS and SMOKE lines.

  If SendMessage can't reach R, spawn a fresh agent as Step 5's
  fallback does (`subagent_type: general-purpose`, `effort: xhigh`,
  description `autopilot: verify`), briefed with Step 5's Phase 5
  message, the owner's answer, the working directory, the branch and
  `plan_path`. Apply the decisions from the `unchanged` check onward to
  the reply.
- `SMOKE: not-run` → record the reason as the smoke gap, if none is
  recorded yet. An `unchanged` that passed the check above counts as a
  pass.
- Otherwise → **Step 6**. Step 5 doesn't run on this lane.

## Step 5 — Verify and push

**Quick-fix lane: skip this step** — R already re-ran the tests,
smoke-tested and pushed in Step 4. Go to **Step 6**.

Resume E via SendMessage with this exact message:

    Phase 5: any review fixes are committed locally in this worktree (there may be none). Re-run the full test suite; do a final smoke test of the golden path plus what the fixes changed; fix trivial findings inline and commit; push the branch (a no-op push is fine).
    Named smoke command: when a smoke test of your change isn't possible here and the project's CLAUDE.md names a smoke command for the area you changed, that command is the smoke test — run it. Its pass is `SMOKE: passed`; its failure is a failed smoke test. It covers only its own area: a changed area with no named command and no possible smoke test keeps SMOKE at not-run, with that area in the reason.
    If SMOKE is not-run, make sure the PR body carries `Smoke test not run: <reason>` (add it with gh pr edit if it's missing). End with these three lines:
    PUSHED: <sha of the remote branch head, equal to local HEAD> | failed: <reason>
    TESTS: pass | fail: <reason>
    SMOKE: passed | not-run: <reason> | failed: <reason>

- **If SendMessage can't reach E,** spawn a fresh agent instead — the
  branch state is on disk, so nothing is lost:
  - `subagent_type: general-purpose`
  - `effort: xhigh` — the same level as E, which it stands in for
  - description `autopilot: verify`
  - brief: the same message, plus the working directory, the branch and
    `plan_path`.
- **Stop** on any of these:
  - `PUSHED: failed`;
  - `TESTS: fail`;
  - `SMOKE: failed`.
- A review with nothing to fix still yields a valid `PUSHED: <sha>`.
- `SMOKE: not-run` → record the reason as the smoke gap, if none is
  recorded yet, and continue.

## Step 6 — CI

1. **Find what posts checks in this repo.** Decide it from the repo and
   its history, never from this PR's `no checks reported`. There are two
   sources:
   - **Workflows**, the files in `.github/workflows/`:

         find "$(git rev-parse --show-toplevel)/.github/workflows" -maxdepth 1 -type f \( -name '*.yml' -o -name '*.yaml' \) 2>/dev/null | head -1

     (Not a `*.yml *.yaml` glob: zsh aborts the whole command when one
     pattern has no match, so a repo with only `.yml` files would print
     nothing.)
   - **Apps**, which post checks without any file in the repo (Cloudflare
     Workers Builds, Vercel, CodeQL). Read them from the last merged PRs:

         gh pr list --state merged --limit 5 --json statusCheckRollup \
           --jq '[.[].statusCheckRollup[] | select(.__typename == "StatusContext" or .workflowName == "") | (.name // .context)] | unique | .[]'

     An app that checked recent PRs will check this one too. If this
     prints any name, the verdict is **applies** (name the app check):
     skip item 2 and go to item 3.

   If neither command prints anything, no CI is configured. Treat that as
   a pass, note `no CI configured` for the summary, and skip the rest of
   this step. If only workflows exist, go to item 2.
2. **Workflows exist → decide whether any of them runs on this PR.**
   Workflows often run only on some paths (a dotfiles repo whose CI runs
   only when its container image changes), so having workflows doesn't
   mean this PR gets checks. Get the PR's changed file names (names
   only, which isn't reading the diff) and its branches:

       gh pr diff <N> --name-only
       gh pr view <N> --json baseRefName,headRefName

   Then read the `on:` block of each workflow file. A workflow
   **applies** when one of its triggers fires on this PR:
   - `pull_request` or `pull_request_target`, when all of these hold:
     - its `branches` / `branches-ignore` admit the base branch;
     - its `types`, if listed, include `opened`, `synchronize` or
       `reopened`;
     - its `paths` / `paths-ignore` admit at least one changed file.
   - `push`, when its `branches` / `branches-ignore` admit the head
     branch and its `paths` / `paths-ignore` admit at least one changed
     file. A `push` that lists only `tags` never fires on a branch.
   - Other events (`schedule`, `workflow_dispatch`, `workflow_call`,
     `workflow_run`, …) never fire on a PR.

   Path filters follow the Actions glob rules: `*` doesn't match `/`,
   `**` does, and a `!` pattern removes the files that the patterns
   before it matched.

   When you can't tell whether a workflow applies, count it as applying.
   Your verdict:
   - **applies** — name the workflow(s);
   - **none applies** — record one short reason for the summary, e.g.
     `sandbox.yml runs only on sandbox/**, .config/fish/** and similar;
     this PR changes scripts/test-i.sh`.
3. **Wait for the checks to register.** Right after a push,
   `gh pr checks` says `no checks reported` even when checks are on
   their way, so one early reading proves nothing. Only the poll running
   out decides, and the verdict sets what that means (below). Poll in a
   **background** Bash command (`run_in_background: true`; a foreground
   `sleep` is blocked): `gh pr checks <N>` every 15 s, until its output
   no longer contains `no checks reported`, for `<tries>` tries:

       for i in $(seq <tries>); do
         gh pr checks <N> 2>&1 | grep -q 'no checks reported' || exit 0
         sleep 15
       done
       exit 1

   - **applies** → 20 tries (5 min);
   - **none applies** → 4 tries (1 min). This only confirms your
     verdict: checks normally register within seconds of the push.

   Wait for its completion notification.
   - **Exit 0** → checks registered; go to item 4. This holds even when
     your verdict was **none applies**: the checks overrule it.
   - **Exit 1 on applies** → **Stop** with `CI didn't start on PR #<N>`.
   - **Exit 1 on none applies** → a pass. Note
     `no CI for this PR — <reason>` for the summary and go to **Step 7**.
4. **Then watch the checks:**

       gh pr checks <N> --watch --interval 30

   with a Bash `timeout` of `600000` (10 min).
   - **The call times out** → run it again, up to 3 calls in total. After
     that, **Stop** with `CI still pending after 30 min`.
   - **Exit 0** → CI green; go to **Step 7**.
   - **Any other result** → **Stop**, and list the failing checks from
     `gh pr checks <N>`.

## Stops

A Stop pauses the run until the owner answers. Print:

    ⏸ autopilot stopped — <step>: <reason>
    <one state line: the branch, the PR if there is one, and what is done>
    <one question>

Then end the turn. No notifications of any kind. When the owner answers,
continue from the stopped step. (A quick-fix Step 4 Stop raised from
R's `PUSHED`, `TESTS` or `SMOKE` line resumes as
[R on the quick-fix lane](#r-on-the-quick-fix-lane) says.)

Stop conditions:

- a PR is already open, or already merged, for this branch at entry (Step 0);
- a `quick-fix` issue has no usable sketch, describes a problem the code
  no longer has, or leaves more than one reasonable fix (Step 1) —
  shifted line numbers don't count;
- E reports a design flaw, an unrecoverable test failure, or a failed
  smoke test it couldn't fix (Steps 3 and 5), or a failed push (Step 5);
- R reports an approved 🔴 as unfixable (Step 4);
- on the quick-fix lane, R reports a failed push, failing tests or a failed smoke test (Step 4);
- CI is red, didn't start although a workflow applies to the PR, or is
  still pending after 30 min (Step 6);
- any phase subagent fails in a way this session can't classify.

## Step 7 — Summary

The end of a clean run.

**A recorded smoke gap is raised or exempt.** Decide which before
printing; with no smoke gap recorded, skip this. The gap is **exempt**
only when every file the PR changes is on the repo's smoke-exempt list.
In every other case it is **raised**.

1. Read the list from the PR's base branch, fetched now. The working
   tree and the `CLAUDE.md` this session loaded at its start can carry
   the run's own edits, so neither counts:

       base=$(gh pr view <N> --json baseRefName -q .baseRefName)
       git fetch -q origin "$base" && git show "origin/$base:CLAUDE.md"

   The list is that file's section headed `Smoke-exempt paths`: each
   bullet starts with one path in backticks. No file, no such section,
   no bullet or a failed command → **raised**.
2. Get the PR's changed file names, a rename under both its names:

       gh api "repos/{owner}/{repo}/pulls/<N>/files" --paginate \
         --jq '.[] | .filename, (.previous_filename // empty)'

   A failed command or an empty result → **raised**.
3. A listed path covers a name when it equals the name, or when it ends
   in `/` and the name starts with it. A listed path is compared
   literally, never as a glob. Every name covered → **exempt**. One
   name uncovered, or any doubt → **raised**.

Print the summary in this shape, omitting any empty section:

    ## 🛬 Autopilot finished — PR #<N> ready for your merge
    ### ⚠️ Decide before merge
    ### 🔗 PR
    ### ✅ Fixed
    ### 📌 Follow-up issues
    ### 🗑️ Dropped by the reviewer
    ### 👉 Next

What goes under each heading:

- **⚠️ Decide before merge** — first, so it can't be missed:
  `Smoke test not run: <reason>` for a raised smoke gap; every 🔴
  among the FILED, LINKED and DROPPED lines; every UNFIXABLE line.
- **🔗 PR** — the link, plus `CI green`, `no CI configured` or
  `no CI for this PR — <reason>`. For an exempt smoke gap, add
  `Smoke test not run (smoke-exempt paths only): <reason>`. On the
  quick-fix lane, add
  `quick-fix lane — spec written from the issue, no brainstorm`; on a
  run that entered through the Step 0 plan-exists shortcut, add
  `quick-fix lane — resumed from an existing plan` instead.
  On a run the owner redirected from the quick-fix lane to a brainstorm,
  add `quick-fix label removed — redirected to a brainstorm`, or
  `quick-fix label removal failed — remove it by hand` when the edit
  failed.
- **✅ Fixed** — the FIXED lines.
- **📌 Follow-up issues** — the FILED lines with their classification,
  plus the LINKED lines (duplicates linked instead of filed). On the
  quick-fix lane, also the spec-time follow-ups, one line each:
  `<url> <title> — needs-brainstorm, filed at spec time`, or
  `<url> <title> — linked at spec time` for a duplicate. A run through
  the Step 0 plan-exists shortcut takes them from the `→ #<N>` markers
  in the Out of scope list of `.superpowers/specs/<slug>.md`: a
  `(linked)` after the marker means a duplicate, and
  `gh issue view <N> --json url,title` gives the url and title.
- **🗑️ Dropped by the reviewer** — the DROPPED lines.
- **👉 Next** — this line (drop the `bd close` sentence when there is no
  feature bead):

  The merge is yours. After merge: `bd close <feature_id>`. To have the PR watched meanwhile, type `/steward`.

The run ends here.
