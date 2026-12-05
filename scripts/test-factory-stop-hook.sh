#!/bin/sh
# Tests the Stop hook in .claude/commands/mc/factory.md's frontmatter.
# Extracts the real hook command from the frontmatter (never a copy) and
# feeds it sample Stop inputs. Prints one ok/FAIL line per case; exits 0
# only when every case passes.
set -u

root=$(git rev-parse --show-toplevel) || exit 1
file="$root/.claude/commands/mc/factory.md"

cmd=$(ruby -ryaml -e '
  fail = ->(msg) { print msg; exit 1 }
  m = File.read(ARGV[0], encoding: "UTF-8").match(/\A---\n(.*?)\n---\n/m) or fail.("no frontmatter")
  fm = YAML.safe_load(m[1])
  fm["description"].is_a?(String) or fail.("description is not a String")
  hook = fm.dig("hooks", "Stop", 0, "hooks", 0)
  hook.is_a?(Hash) or fail.("no hooks.Stop[0].hooks[0]")
  hook["type"] == "command" or fail.("hooks.Stop[0].hooks[0].type is not command")
  hook["command"].is_a?(String) or fail.("hooks.Stop[0].hooks[0].command is not a String")
  print hook["command"]
' "$file")
if [ $? -ne 0 ]; then
  echo "FAIL extraction: $cmd"
  exit 1
fi
echo "ok extraction"

failed=0

# check <n> <allow|block> <jq -n expression building the Stop input> [<reason substring> [<jq condition on the block>]]
check() {
  n=$1 expect=$2 want=${4-} cond=${5:-true}
  json=$(jq -nc "$3") || { echo "FAIL $n: bad input expression"; failed=1; return; }
  out=$(printf '%s' "$json" | /bin/sh -c "$cmd")
  rc=$?
  case $expect in
    allow)
      if [ "$rc" -eq 0 ] && [ -z "$out" ]; then echo "ok $n allow"
      else echo "FAIL $n: expected allow, got rc=$rc out=$out"; failed=1; fi ;;
    block)
      if [ "$rc" -eq 0 ] && [ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && printf '%s' "$out" \
        | jq -e --arg s "$want" '.decision == "block" and (.reason | startswith("Headless /mc:factory run:")) and (.reason | contains("factory.md")) and (.reason | contains($s)) and ('"$cond"')' >/dev/null 2>&1
      then echo "ok $n block"
      else echo "FAIL $n: expected block, got rc=$rc out=$out"; failed=1; fi ;;
    *) echo "FAIL $n: unknown expectation $expect"; failed=1 ;;
  esac
}

check 1 block '{background_tasks: [{id: "a1", type: "subagent", status: "running", description: "autopilot: execute"}],
               last_assistant_message: "Dispatched E."}' 'autopilot: execute'
check 2 allow '{last_assistant_message: "Dispatched E."}'
check 3 allow '{background_tasks: [],
               last_assistant_message: "## 🛬 Autopilot finished — PR #12\n…\nFACTORY: merge-ready PR #12"}'
check 4 allow '{background_tasks: [],
               last_assistant_message: "⏸ autopilot stopped — Step 3: x\nstate\nq?\nFACTORY: stopped — Step 3: x\n\n  \n"}'
check 5 block '{background_tasks: [], last_assistant_message: "FACTORY: merge-ready PR #12\nDone."}'
check 6 block '{background_tasks: [], last_assistant_message: "Plan written."}'
check 7 block '{background_tasks: [], last_assistant_message: "  FACTORY: merge-ready PR #12"}'
check 8 block '{background_tasks: [], last_assistant_message: "`FACTORY: merge-ready PR #12`"}'
check 9 block '{background_tasks: []}'

# Case 10: jq missing from PATH (launchd env). The hook must fail safe:
# never exit 2 (a blocking error) and never print a block decision.
json=$(jq -nc '{background_tasks: [], last_assistant_message: "Plan written."}')
out=$(printf '%s' "$json" | PATH=/nonexistent /bin/sh -c "$cmd" 2>/dev/null)
rc=$?
if [ "$rc" -ne 2 ] && ! printf '%s' "$out" | grep -q '"block"'; then
  echo "ok 10 no-jq fails safe (rc=$rc)"
else
  echo "FAIL 10: expected rc!=2 and no block without jq, got rc=$rc out=$out"; failed=1
fi

# Blocks every time: no early allow once a block has already nudged the turn.
check 11 block '{background_tasks: [], stop_hook_active: true, last_assistant_message: "Plan written."}'

# Background work blocks even after a final FACTORY: line.
check 12 block '{background_tasks: [{id: "a1", type: "subagent", status: "running", description: "autopilot: review"}],
                last_assistant_message: "FACTORY: merge-ready PR #12"}' 'print that whole final message again'
# …and on a stop_hook_active re-entry.
check 13 block '{background_tasks: [{id: "b1", type: "shell", status: "running", command: "gh pr checks 12"}],
                stop_hook_active: true, last_assistant_message: "Waiting."}' 'gh pr checks 12'
# The wait reason says how to wait in-turn and how to drop a stray task:
# TaskStop needs the task id, so the reason names it.
check 14 block '{background_tasks: [{id: "m1", type: "monitor", status: "running", description: "tail -f x.log"}],
                last_assistant_message: "Waiting."}' 'TaskStop'
check 14b block '{background_tasks: [{id: "m1", type: "monitor", status: "running", description: "tail -f x.log"}],
                 last_assistant_message: "Waiting."}' 'monitor m1: tail -f x.log'
# A hostile description: quotes, backslash, newline, 2000 chars → still one valid block, reason under 1000 chars.
check 15 block '{background_tasks: [{id: "a2", type: "subagent", status: "running",
                description: ("say \"hi\" \\ then\nnext " + ("x" * 2000))}],
                last_assistant_message: "Waiting."}' 'sleep 120' '(.reason | length) < 1000'

# Case 16: case 10 with a background task running. Without jq the hook
# still fails safe: no exit 2, no block decision.
json=$(jq -nc '{background_tasks: [{id: "a1", type: "subagent", status: "running"}], last_assistant_message: "Waiting."}')
out=$(printf '%s' "$json" | PATH=/nonexistent /bin/sh -c "$cmd" 2>/dev/null)
rc=$?
if [ "$rc" -ne 2 ] && ! printf '%s' "$out" | grep -q '"block"'; then
  echo "ok 16 no-jq with background work fails safe (rc=$rc)"
else
  echo "FAIL 16: expected rc!=2 and no block without jq, got rc=$rc out=$out"; failed=1
fi

exit $failed
