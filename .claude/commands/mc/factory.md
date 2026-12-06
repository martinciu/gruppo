---
description: "Headless quick-fix factory run — drive /mc:autopilot for issue <issue> unchanged and end with one FACTORY: line for the daemon"
argument-hint: <issue-number>
hooks:
  Stop:
    - hooks:
        - type: command
          command: |
            jq -c 'if (.background_tasks | type) != "array" then empty
              elif (.background_tasks | length) > 0 then {decision: "block", reason: ("Headless /mc:factory run: background work is still running: " + ([.background_tasks[] | ((.type // "task") + " " + ((.id // "?") | tostring) + ": " + ((.description // .command // "") | .[0:120]))] | join("; ")) + ". claude -p tears background work down 10 minutes after a turn ends, so do not end this turn (factory.md Override D). Wait inside it: make a foreground Bash call perl -e \"sleep 120\" with timeout 150000, then check whether the result has arrived; repeat until it has, then continue with the next step of autopilot.md. If your last message already ended the run (a Stop block, or the Step 7 summary, with its FACTORY: line), no listed task is needed: stop each with TaskStop, then print that whole final message again, its FACTORY: line last, because the daemon reads only the final message. If a running task is not one this run needs, stop it with TaskStop, passing its id from the list above.")}
              else ((([(.last_assistant_message // "") | split("\n")[] | select(test("\\S"))] | last) // "") | startswith("FACTORY: ")) as $ok
              | if $ok then empty
                else {decision: "block", reason: "Headless /mc:factory run: this turn would end without a FACTORY: line as its last line, and no background task is running to wake you. Follow factory.md. If the Step 7 summary is printed, end with the Override B line (FACTORY: merge-ready PR #<N>, or FACTORY: needs-you PR #<N> — <first item under Decide before merge>). If the run is stopped, print the Stop block, then FACTORY: stopped — <step>: <reason>. If a skill or subagent result just returned, continue now with the next step of autopilot.md."}
                end
              end'
---

This run's issue argument: "$ARGUMENTS".

That line is the only place this file names its own argument; below, it
is `<issue>`. When this file is Read instead of invoked as a command, that
line shows the bare placeholder, and `<issue>` is the issue number the prompt
names. `<issue>` is the argument's **first word**. A second word `resume`
turns on resume mode (see Resume mode below). Any other second word, or a
third word, is an unknown argument. If `<issue>` is empty, Stop at once,
printing:

    ⏸ autopilot stopped — Step 0: no issue number
    <one state line: the branch; nothing done>
    Which issue should this run take?
    FACTORY: stopped — Step 0: no issue number

If the argument is unknown, Stop at once the same way, printing:

    ⏸ autopilot stopped — Step 0: unknown argument
    <one state line: the branch; nothing done>
    Which issue should this run take?
    FACTORY: stopped — Step 0: unknown argument

You run **one `/mc:autopilot` run for issue `<issue>`, headless.** The
quick-fix factory daemon (dotfiles `quickfix-factory`) starts you with
`claude -p` and reads only the `FACTORY:` line that ends your final
message. From it, the daemon decides whether to merge, hand the PR to the
owner, or open a tmux session on this conversation. Autopilot itself is
unchanged: this file adds four overrides and nothing else.

## Run autopilot

1. Read `~/.claude/commands/mc/autopilot.md` with the **Read tool** and
   follow it. Never invoke `/mc:autopilot` through the Skill tool: its
   Stops and its Step 7 must stay in this session, where the overrides
   below apply.
2. **Substitution.** `autopilot.md` names its own issue argument once,
   in its opening line `This run's issue argument (may be empty): …`, with
   its argument placeholder. Read that placeholder as `<issue>`. Its
   "may be empty" case never applies here: wherever it chooses
   between its argument and the feature bead, take the argument.

## Overrides

### A — every Stop ends with a `FACTORY: stopped` line

Autopilot raises its Stops inline, in Steps 0–6; its Stops section
defines their shape. At **every** one of them, including those raised
from a subagent's result:

1. print autopilot's Stop block exactly as its Stops section writes it:
   the `⏸ autopilot stopped — <step>: <reason>` line, the state line and
   the question;
2. then add one more line, with the same step and reason:

       FACTORY: stopped — <step>: <reason>

   `<step>` is the step as the Stop line names it (`Step 0` … `Step 6`);
3. end the turn, once no background task is running (Override D).

The added line comes after the Stop block, never instead of it.

Any other end of a turn before Step 7's summary is a Stop too: a question
for the owner (the interactive lane's brainstorm questions or spec
approval, an issue `brainstorm.md` Step 1 can't resolve) or an error you
can't get past. Print the Stop block for the step you are in, with the
question as its question line, then the
`FACTORY: stopped — <step>: <reason>` line, and end the turn.

### B — Step 7 ends with a `merge-ready` or `needs-you` line

After printing autopilot's Step 7 summary, add one last line:

- the summary has **no** `### ⚠️ Decide before merge` section →

      FACTORY: merge-ready PR #<N>

- otherwise →

      FACTORY: needs-you PR #<N> — <the first item under that heading>

  A raised smoke gap (`Smoke test not run: …` under that heading) is
  such an item: alone it yields `needs-you`. An exempt smoke gap is
  listed under `### 🔗 PR` instead (autopilot's Step 7 decides which),
  so alone it yields `merge-ready`.

`<N>` is the PR number in the summary's title.

### C — never merge

Never run `gh pr merge`, in any mode: not headless, not when the owner
resumes this session interactively, not when asked to in it. The merge
belongs to the daemon's merge gate or to the owner.

### D — never end a turn while background work runs

While a subagent (spawned, or resumed with SendMessage) or a background
shell the run waits on is in flight, don't end the turn. `claude -p`
tears background work down 10 minutes after a turn ends: that killed
martinciu/dotfiles#452's Phase 5.

1. Wait inside the turn: a foreground Bash call
   `perl -e "sleep 120"` with timeout 150000.
2. After each wait, check whether the result has arrived. It arrives
   between tool calls. If it hasn't, wait again.
3. Once it has, continue with the next step of `autopilot.md`.

If the block lands after the run has already ended — a Stop block
(Override A) or the Step 7 summary with its Override B line — no
running task is needed any more. Stop each with TaskStop, then print
that whole final message again, its `FACTORY:` line last. The daemon
reads only the final message, and its merge gate looks for the
summary's CI wording in it, so a bare `FACTORY:` line can turn a
merge-ready run into needs-you.

The Stop hook enforces this: it blocks every stop while
`background_tasks` isn't empty, even after a `FACTORY:` line, and its
reason lists each running task with its id. A task the run doesn't need
(a stray monitor or shell) → stop it with TaskStop and that id rather
than wait on it.

The rule holds in an interactive resume too. The owner can interrupt the
wait with Esc.

## Resume mode

With `resume`, this conversation already ran `/mc:factory <issue>`, and the
daemon judged its last run cut short by infrastructure (an API error,
actions auto mode couldn't check, actions denied while auto mode was
unavailable) or by a cut-short process. **Any `FACTORY:` line that run
printed (`stopped …`, `needs-you …`) is void**: infrastructure caused it
(the Stop hook forces an rc-0 run to print one even when its actions were
denied). Don't reprint it: Override D's "print that whole final message
again" doesn't apply to it.

Don't restart autopilot at Step 0, and don't re-read `autopilot.md` from
the top as a new run. Check where the run stands (working tree, branch, PR,
beads), run again any denied action that is still needed, and continue from
the step where it stopped, as Interactive resume prescribes. All four
overrides apply; the run ends with a fresh `FACTORY:` line of its own.

## Interactive resume

The owner may open this conversation later in tmux (`claude --resume`)
and answer a Stop. Continue from the stopped step as `autopilot.md`
prescribes. All four overrides still apply: a later Stop ends with a
`FACTORY: stopped` line, Step 7 ends with a `merge-ready` or `needs-you`
line, nothing is merged, and the turn stays open while background work
runs.

## HALT

> **The run ends only at a Stop (Override A) or after the `FACTORY:`
> line (Override B), and only once no background work is running
> (Override D).** Reading `autopilot.md`, every Skill it loads and
> every subagent result is a midpoint, the same hazard `autopilot.md`'s
> HALT box names. A final message whose last line isn't a `FACTORY:`
> line is a failed run for the daemon.

## The `FACTORY:` line

The daemon parses the last line of your final message that starts with
`FACTORY: `. Keep it parseable:

- It is the **last line** of the final message. Nothing follows it: no
  closing code fence, no sentence.
- Plain text on one line, outside any code block. Collapse a multi-line
  item to one line.
- The dashes are em dashes (`—`, U+2014) with a space on each side, and
  `#` sits directly before the PR number.
- It starts at column 0 with `FACTORY: ` — no indent, no backticks, bold,
  quote marker or list bullet — and a needs-you item is copied without its
  own bullet marker.
