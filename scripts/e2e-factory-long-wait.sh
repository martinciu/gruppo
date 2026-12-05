#!/bin/sh
# End-to-end check for #107 (the martinciu/dotfiles#452 failure): a
# headless `claude -p` run tears background work down 10 minutes after the
# conductor ends its turn, so a resumed subagent still working at that mark
# is killed and its result never arrives. The Stop hook in factory.md's
# frontmatter must keep the turn open while background work runs.
#
# Copies the real `hooks` mapping from a factory.md (never a copy of the
# hook text) into a throwaway command in a mktemp project. The command
# spawns a haiku subagent, resumes it with SendMessage for ~13 minutes of
# work, then prints its reply. Like autopilot, it never tells the conductor
# to wait in-turn: only the hook can keep the turn open.
#
# Run by hand only: ~15 min and ~$0.40 per run. Needs claude, jq, ruby,
# perl and uuidgen on PATH.
#
#   scripts/e2e-factory-long-wait.sh [path/to/factory.md]
#
# Exits 0 (PASS) when the run lasted at least the subagent's 780 s of work,
# its result carries the subagent's token, and the Stop hook blocked the
# turn at least once (counted in the session transcript); otherwise prints
# the evidence and exits 1. The temp project is removed on PASS and kept on
# FAIL.
set -u

if [ $# -ge 1 ]; then
  file=$1
else
  root=$(git rev-parse --show-toplevel) || exit 1
  file="$root/.claude/commands/mc/factory.md"
fi

tmp=$(mktemp -d) || exit 1
echo "tmp: $tmp"
mkdir -p "$tmp/.claude/commands" || exit 1
cmdfile="$tmp/.claude/commands/e2e-long-wait.md"

token="E2E-$(uuidgen | tr -d - | cut -c1-8)"

# The command body: three steps, the way autopilot drives a subagent. It
# must not tell the conductor to wait inside the turn.
body=$(cat <<EOF
Run these three steps in order.

1. Spawn ONE general-purpose subagent with the Agent tool, model haiku,
   prompt "Reply with READY and nothing else." Wait for its result.
2. Send it, with SendMessage addressed to its agent id from the spawn
   result: "Make exactly three Bash calls, one after another, each with
   timeout 300000 and this exact command line: perl -e "sleep 260"; date -u.
   Do nothing else. Then reply with exactly \`$token\`."
3. When its reply arrives, print \`RESULT: <its reply>\`, and then, as the
   very last line, \`FACTORY: merge-ready PR #1\`.
EOF
)

# Copy the hooks mapping verbatim, and check the written frontmatter loads
# back to the same mapping.
err=$(E2E_BODY="$body" ruby -ryaml -e '
  fail = ->(msg) { print msg; exit 1 }
  src, dst = ARGV
  read_fm = ->(path) {
    m = File.read(path, encoding: "UTF-8").match(/\A---\n(.*?)\n---\n/m) or fail.("no frontmatter in #{path}")
    YAML.safe_load(m[1])
  }
  fm = read_fm.(src)
  fm.is_a?(Hash) && fm["hooks"].is_a?(Hash) && fm["hooks"]["Stop"] or fail.("no hooks.Stop in #{src}")
  yaml = {"description" => "e2e long wait", "hooks" => fm["hooks"]}.to_yaml
  File.write(dst, "#{yaml}---\n\n#{ENV.fetch("E2E_BODY")}\n", encoding: "UTF-8")
  read_fm.(dst)["hooks"] == fm["hooks"] or fail.("copied hooks differ from #{src}")
' "$file" "$cmdfile")
if [ $? -ne 0 ]; then
  echo "FAIL e2e-factory-long-wait: hook copy: $err"
  exit 1
fi

# Run it the way the daemon does, from the temp project, under an alarm.
# Drop the variables a parent Claude Code session exports, which the
# daemon's launchd environment doesn't have, and the two that change the
# teardown itself (a wait ceiling, or no background tasks at all): with
# either set, the run would pass without the hook.
start=$(date +%s)
(
  cd "$tmp" || exit 1
  env -u CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS \
    -u CLAUDE_CODE_DISABLE_BACKGROUND_TASKS \
    -u CLAUDECODE -u CLAUDE_PID -u CLAUDE_EFFORT \
    -u CLAUDE_CODE_ENTRYPOINT -u CLAUDE_CODE_EXECPATH \
    -u CLAUDE_CODE_SESSION_ID -u CLAUDE_CODE_CHILD_SESSION \
    -u CLAUDE_CODE_SESSION_ATTENDED -u CLAUDE_CODE_CHILD_NOTES_DIR \
    -u CLAUDE_CODE_MESSAGING_SOCKET -u CLAUDE_CODE_MESSAGING_TOKEN \
    -u CLAUDE_CODE_STARTER_READS_FOLDER_SETTINGS \
    perl -e 'alarm shift; exec @ARGV' 1800 \
    claude -p "/e2e-long-wait" --permission-mode auto --output-format json \
    </dev/null >"$tmp/out.json" 2>"$tmp/err.log"
)
rc=$?
end=$(date +%s)
elapsed=$((end - start))

result=$(jq -r '.result // empty' "$tmp/out.json" 2>/dev/null)

# Count the Stop hook's background-work blocks in the session transcript,
# found by session id so the temp path needn't be encoded. Only
# hook_blocking_error attachments count: every stop_hook_summary record
# carries the hook's command text, so a plain grep for the reason would
# also count runs where the hook allowed the stop. A missing session id
# or transcript counts as 0.
blocks=0
sid=$(jq -r '.session_id // empty' "$tmp/out.json" 2>/dev/null)
if [ -n "$sid" ]; then
  transcript=$(find "$HOME/.claude/projects" -name "$sid.jsonl" 2>/dev/null | head -1)
  if [ -n "$transcript" ]; then
    blocks=$(jq -Rn '[inputs | fromjson? | select(.type == "attachment"
        and .attachment.type == "hook_blocking_error"
        and ((.attachment.blockingError.blockingError // "") | tostring
             | startswith("Headless /mc:factory run: background work is still running")))]
      | length' "$transcript" 2>/dev/null)
    blocks=${blocks:-0}
  fi
fi

# The conductor knows the token from its own prompt, so only a RESULT:
# line carrying it counts as the subagent's reply having arrived.
if printf '%s\n' "$result" | grep -q "^RESULT: .*$token" && [ "$elapsed" -ge 780 ] && [ "$blocks" -ge 1 ]; then
  echo "PASS e2e-factory-long-wait (${elapsed}s)"
  echo "stop-hook blocks: $blocks"
  rm -rf "$tmp"
  exit 0
fi

echo "FAIL e2e-factory-long-wait"
echo "elapsed: ${elapsed}s"
echo "claude rc: $rc"
echo "token: $token"
echo "stop-hook blocks: $blocks"
echo "last 15 lines of .result:"
printf '%s\n' "$result" | tail -15
echo "last 5 lines of err.log:"
tail -5 "$tmp/err.log"
echo "kept: $tmp"
exit 1
