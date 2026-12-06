---
description: Drive a GitHub issue from brainstorm → spec → plan → review-note, grounded in project skills and context7 docs
argument-hint: "[issue-number]"
---

You are driving a GitHub issue in the current repo from brainstorm all the way to a saved plan and review-note. **Resolve the issue two ways:** if `$ARGUMENTS` is a non-empty issue number, use it directly; if it is empty — the usual case when launched by the `i` worktree launcher — resolve the issue from the current branch's **feature bead** (`i` has already pulled the issue into beads via `bd github pull` and labelled it `branch:<name>`). Do not stop after the spec — continue through `superpowers:writing-plans` and `/mc:review-note`, and finish only once all three artifacts (spec, plan, review-note) are on disk.

## Beads integration (optional)

If `bd status` exits 0 (beads is installed AND a `.beads/` is reachable
by walking up from CWD — usually because the primary repo has been
`bd init`'d), the command additionally records per-feature state in
beads. Otherwise the command behaves exactly as documented below —
no extra prompts, no banner.

Detection one-liner:

    bd status >/dev/null 2>&1 || skip_beads=1

Every `bd ...` invocation below is guarded by `[ -z "$skip_beads" ]`. A
failure inside a guarded block **never** blocks the underlying workflow
step — log the error, continue.

**This command never runs `bd init`.** Auto-initialising from a worktree
historically picked up the worktree's directory name as the bd
`issue_prefix` (e.g. `198-nord-`), which gets baked into every bead's
ID forever and survives the worktree's removal. Initialisation is now
a one-time manual step per repo — see *Setup* in `/mc:workflow`'s
"Beads as the per-feature state spine" section. If `bd status` exits
non-zero here, the beads-pinning steps simply skip; the spec / plan /
review-note workflow still runs to completion.

## Step 1 — Resolve the issue

**With an explicit number** (`$ARGUMENTS` non-empty — manual `/mc:brainstorm <N>`):

```sh
gh issue view $ARGUMENTS --json number,title,body,labels,comments,url
```

**Without a number** (launched by `i`): resolve it from the current branch's
feature bead, which `i` created via `bd github pull` and labelled `branch:<name>`:

```sh
branch=$(git symbolic-ref --short HEAD)
feature_id=$(bd list --label "branch:$branch" --type feature --json | jq -r '.[0].id // empty')
bd show "$feature_id" --json   # title + body (imported from the issue) + external_ref
```

The issue number is the trailing segment of the bead's **id** (`<prefix>-<N>`,
created that way by `i` / the manual flow), and equivalently the trailing
digits of its `external_ref`
(`https://github.com/<owner>/<repo>/issues/<N>`) — use it wherever this doc
references the issue below.

Read the title, body, and any comments carefully. If **neither** an explicit
number **nor** a resolvable feature bead is available, stop and tell the user.

## Step 2 — Classify the work surface and load skills

Based on the issue content, decide which surfaces it touches (language, framework, libraries, subsystem). Then:

1. Check the project's `CLAUDE.md` (and `CLAUDE.local.md`) for any project-specific skill conventions or required-skill mappings — projects often pin a bundle like `samber/cc-skills-golang:*`, a Rails skill set, etc. with a surface→skill table. Follow whatever the project specifies.
2. Load each identified skill via the `Skill` tool **before** proposing any design. Loading skill content as design inputs is the whole point — don't skim, don't defer.
3. If the issue references a third-party library, framework, SDK, or CLI tool, call `mcp__plugin_context7_context7__resolve-library-id` + `mcp__plugin_context7_context7__query-docs` to ground recommendations in current docs. Do this **before** proposing a design that depends on the library, not after.
4. Load `superpowers:brainstorming` last — it drives the rest of the session.

State your classification in one sentence ("Issue touches cache + CLI surfaces — loading `<skill-a>` and `<skill-b>`"). If the project has no skill conventions and the issue is pure UX/copy/config, say so and skip skill loading.

## Step 3 — Brainstorm → spec

Follow `superpowers:brainstorming` exactly. Reminders that frequently get skipped:

- **One clarifying question at a time.** No bundles, no shortcuts, even in auto mode.
- **No code, no design, no plan** until intent is locked in.
- The spec goes under `.superpowers/specs/` — never `docs/superpowers/`, never committed.
- Reference issue #$ARGUMENTS in the spec frontmatter so it can be traced.

**The `quick-fix` label at spec approval.** `quick-fix` means the issue
needs no brainstorm, so a spec the owner approves in this conversation
takes the label off. `<N>` is the issue number from Step 1.

1. Before you ask the owner to approve the spec or its short design,
   read the issue's labels:

       gh issue view <N> --json labels

   Go on to item 2 only when `quick-fix` is among them. Otherwise this
   rule is done: ask for the approval as usual.
2. End the approval request with this line:

       Approving removes the `quick-fix` label from #<N>, because the issue was brainstormed. Say "keep the label" to leave it on.

3. When the owner approves: if they said to keep the label, in the
   approval or earlier in this conversation, leave it on. Otherwise
   remove it:

       gh issue edit <N> --remove-label quick-fix

   Only the owner's word keeps the label.
4. Print one line with the outcome: `quick-fix label removed from #<N>`
   or `quick-fix label kept on #<N>`.

If a `gh` command here fails, tell the owner in one line to check the
`quick-fix` label on #<N> by hand, skip what is left of this rule, and
carry on with the approval or with Step 4. The label never holds up the
spec.

Do **not** stop here. Once the spec is written and the user has confirmed it captures intent, continue to Step 4.

## Step 4 — Write the plan

Load `superpowers:writing-plans` and follow it to convert the spec into an implementation plan.

- Plan file goes under `.superpowers/plans/` (gitignored — never `docs/superpowers/`, never committed).
- Reference both the spec path and issue #$ARGUMENTS in the plan frontmatter.
- Keep skill context loaded — task breakdowns should reflect the idiomatic patterns from the skills loaded in Step 2, not retrofit them later.
- Apply the inline-vs-SDD guidance from `~/.claude/CLAUDE.md` when shaping tasks: state the chosen execution mode and reason in the plan and write `execution: inline` or `execution: sdd` into its frontmatter — `/mc:execute` reads it to pick the executor.

## Step 5 — Pin feature state in beads (optional)

If `bd status` exits 0, pin per-feature state. Otherwise skip — do
**not** attempt to `bd init`; surface a one-line note ("bd reachable
but no `.beads/` found — initialise once per repo per `/mc:workflow`
§ Setup, then re-run") and continue with the workflow.

1. **Adopt or create** the feature bead, then pin the artefact paths. When
   `i` launched this session the bead already exists (pulled from GitHub,
   labelled `branch:$branch`, linked by `external_ref`) — adopt it. In the
   manual `/mc:brainstorm <N>` flow it doesn't exist yet — create it.

       branch=$(git symbolic-ref --short HEAD)
       feature_id=$(bd list --label "branch:$branch" --type feature --json | jq -r '.[0].id // empty')

       if [ -n "$feature_id" ]; then
         # i flow — adopt the bead i created (id already <prefix>-<N>);
         # just set the distilled description.
         bd update "$feature_id" --type feature --description "<one-sentence summary>"
       else
         # manual flow — id mirrors the issue number: <prefix>-<N>.
         prefix=$(bd config get issue_prefix 2>/dev/null | tail -n1)
         feature_id="${prefix}-$ARGUMENTS"
         if bd show "$feature_id" --json >/dev/null 2>&1; then
           # already exists (re-run, or label lookup missed) — adopt, never
           # `bd create --id` an existing id: it is a silent destructive upsert.
           bd update "$feature_id" --type feature --description "<one-sentence summary>"
         else
           bd create --id "$feature_id" \
             --type feature --priority P1 \
             --labels "branch:$branch" \
             --external-ref "<issue URL from Step 1's gh issue view .url>" \
             --description "<one-sentence summary>" \
             "<gh issue title>" >/dev/null
         fi
       fi
       bd comment "$feature_id" "slug: <slug>"
       bd comment "$feature_id" "spec: .superpowers/specs/<slug>.md"
       bd comment "$feature_id" "plan: .superpowers/plans/<slug>.md"
       bd comment "$feature_id" "review-note: .superpowers/review-notes/<slug>.md"

   The three artefact-path comments let `/mc:execute` and `/mc:review`
   resolve their inputs without re-parsing the slug. Substitute the
   actual slug; do not leave the literal `<slug>` token. (No `github-issue:`
   comment — the bead's `external_ref` is the structured link to the issue.)

   **`--description` is a single sentence** distilled from the spec
   you just wrote — what this feature *does*, in plain prose. Not the
   issue title verbatim, not a multi-paragraph summary. One sentence,
   declarative, no trailing period required. Example: "Wire beads as
   the per-feature state spine across the `/mc:*` workflow."

2. Print a one-line footer ack:

       echo "bead $feature_id created"

Failure handling: if step 1's `bd create`/`bd update` fails (bd unreachable,
schema error, prefix validation), log the error and skip step 2; the spec and
plan remain on disk and the workflow continues to Step 6 (handoff) and
Step 7 (review note). **Do not let one bd failure cascade into
skipping the rest of Step 5** — that loses the feature bead even when
bd is otherwise healthy.

## Step 6 — Finish

The plan will be executed in a **fresh session** on the default model.
Delegation to cheaper typer tiers happens at the subagent level during
execution and fixes — see `/mc:workflow` § Model tiers. Your job here is
to hand off cleanly.

Confirm to the user:

1. The spec path under `.superpowers/specs/`.
2. The plan path under `.superpowers/plans/`.
3. The review-note path that will be written in Step 7:
   `.superpowers/review-notes/<slug>.md` (substitute the actual slug).
4. **Execution-mode recommendation.** Based on the plan's task profile and
   the inline-vs-SDD guidance in `~/.claude/CLAUDE.md`, recommend one:
   - **Inline** (`executing-plans`) — cheaper when most tasks
     are mechanical/byte-exact (TOML/YAML/HTML/config edits, dotfiles,
     cheatsheets). Skips SDD's per-task review token overhead.
   - **SDD** (`subagent-driven-development`) — worth the
     review-token overhead when tasks are real code with logic and
     judgment (~50–300 LOC per task, multi-file integration).

   State the reason in one sentence ("Inline — all tasks are byte-exact
   TOML edits" / "SDD — each task is ~150 LOC of TS with branching
   logic").

   If the owner picks the other mode — at writing-plans' Execution
   Handoff or after this recommendation — rewrite the plan's
   `execution:` frontmatter to match before printing the command:
   `/mc:execute` reads the mode from there.

5. **Paste-ready command** for the execution session. Print the exact slash
   command in a fenced code block so it is one-click copyable. Format:

   ````
   ```
   /mc:execute
   ```
   ````

   The same command runs either mode: `/mc:execute` reads the plan from
   the feature bead and the mode from the plan's frontmatter (without
   beads it asks for the plan path — give it `.superpowers/plans/<slug>.md`
   with the actual slug). Remind the user to start a fresh session first
   (`claude` in a fresh terminal) before pasting.

Do not start implementation yourself.

## Step 7 — Review note (must be last)

Only **after** Steps 5 (bd-create) and 6 (handoff summary) have both
completed, invoke the `/mc:review-note` slash command.

**Argument format — critical:** the argument becomes the filename. Pass
the **bare slug only** — no directory prefix, no `.md` extension. Derive
it from the plan filename:

- Plan path: `.superpowers/plans/2026-05-14-chart-colors-per-unit.md`
- Slug to pass: `2026-05-14-chart-colors-per-unit`
- Resulting note path: `.superpowers/review-notes/2026-05-14-chart-colors-per-unit.md`

Do **not** pass the full plan path — that produces a nested
`.superpowers/review-notes/.superpowers/plans/<file>.md.md` directory
mess.

`/mc:review-note` handles frontmatter on its own — do not post-process
the generated note to add `spec:` or `plan:` pointers (that contradicts
the command's distillation rule).

> **Why this step is last.** Invoking a slash command via the `Skill`
> tool loads that command's instructions as the active context. When
> the invoked skill finishes, the assistant frequently treats the whole
> workflow as done and stops — silently skipping any remaining steps of
> `/mc:brainstorm`. (Observed on `243-schema-missmatch` 2026-05-19: bd
> create and handoff summary both got dropped.) Placing
> `/mc:review-note` last makes this exit benign — the bead is already
> in beads, the handoff is already on screen, and the review note
> landing on disk is the natural end of the workflow.

Stop here.

Begin now with Step 1.
