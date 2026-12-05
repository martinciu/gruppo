# gruppo

A coordinated set of Claude Code plugins — skills, hooks, and helpers
that I use day-to-day. Install one, all, or none.

## Install

    /plugin marketplace add martinciu/gruppo
    /plugin install <plugin-name>

## Plugins

| Plugin          | What it does                                              |
|-----------------|-----------------------------------------------------------|
| session-stats   | Token usage, cost, runtime, per-model breakdown           |
| session-finder  | Find and recover past sessions; produces the right resume command incl. worktree restore |

## Development

Plugins in this repo are authored as plain files (Markdown skills,
JSON manifests, occasional shell scripts). To work on one with live
reload, symlink it into your user-global skills directory:

    git clone https://github.com/martinciu/gruppo ~/code/gruppo

    ln -s ~/code/gruppo/plugins/session-stats/skills/session-stats \
          ~/.claude/skills/session-stats

Edits in the repo are picked up immediately — Claude Code loads the
skill via the user-global path. No install step, no reload.

To verify the **plugin install path** (what consumers see) before
publishing a change, register the working tree as a local marketplace:

    /plugin marketplace add ~/code/gruppo
    /plugin install <plugin-name>

After verification, remove it: `/plugin marketplace remove gruppo`.

## Commands

`.claude/commands/mc/` contains personal slash commands that wire together
the [superpowers](https://github.com/superpowers) workflow. They are not
shipped with any plugin — symlink them manually if you want them:

    ln -s ~/code/gruppo/.claude/commands/mc ~/.claude/commands/mc

| Command                  | What it does                                              |
|--------------------------|-----------------------------------------------------------|
| `/mc:brainstorm`   | Drive a GitHub issue from brainstorm → spec → plan → review-note |
| `/mc:execute`            | Resolve plan from the feature bead, transition `in_progress → awaiting_review`, run the plan inline or via SDD — no executor final review, `/mc:review` follows |
| `/mc:review`          | Review a finished PR against its plan and review-focus note (slug arg optional — resolved from feature bead) |
| `/mc:fix`                | Apply fixes at the right model tier (fast typer / mid typer / inline) |
| `/mc:review-note`        | Distill brainstorm context into a one-page review-focus note |
| `/mc:autopilot`          | One command: brainstorm as usual (none for `quick-fix` issues), then execute → review → fix → verify → CI via fresh subagents (lighter for `quick-fix` issues: one reviewer, no separate verify); stops at a PR for you to merge |
| `/mc:factory`            | Headless run of `/mc:autopilot` for one quick-fix issue; ends with a `FACTORY:` line the quick-fix factory daemon (dotfiles `quickfix-factory`) reads (a frontmatter Stop hook blocks a final message without it, and keeps the turn open while background work runs) — the daemon's merge gate or you merge, never the command |

## License

MIT
