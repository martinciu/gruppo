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

# check <n> <allow|block> <jq -n expression building the Stop input>
check() {
  n=$1 expect=$2
  json=$(jq -nc "$3") || { echo "FAIL $n: bad input expression"; failed=1; return; }
  out=$(printf '%s' "$json" | /bin/sh -c "$cmd")
  rc=$?
  case $expect in
    allow)
      if [ "$rc" -eq 0 ] && [ -z "$out" ]; then echo "ok $n allow"
      else echo "FAIL $n: expected allow, got rc=$rc out=$out"; failed=1; fi ;;
    block)
      if [ "$rc" -eq 0 ] && printf '%s' "$out" \
        | jq -e '.decision == "block" and (.reason | startswith("Headless /mc:factory run:")) and (.reason | contains("factory.md"))' >/dev/null 2>&1
      then echo "ok $n block"
      else echo "FAIL $n: expected block, got rc=$rc out=$out"; failed=1; fi ;;
    *) echo "FAIL $n: unknown expectation $expect"; failed=1 ;;
  esac
}

check 1 allow '{background_tasks: [{id: "a1", type: "subagent", status: "running"}],
               last_assistant_message: "Dispatched E."}'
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

exit $failed
