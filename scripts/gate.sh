#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
# Each step's time, so a commit's Gate: trailer quotes it without a second, timed run. Every step runs, so one round
# shows every failure, and linux.sh, which shares no build with the others, runs beside them.
start=$SECONDS
failed=()
step() {
  local began=$SECONDS
  if "$@"; then
    echo "gate: $* took $((SECONDS - began)) s"
  else
    echo "gate: FAIL at $* after $((SECONDS - began)) s"
    failed+=("$*")
  fi
}
linux_log=$(mktemp)
(
  began=$SECONDS
  if scripts/linux.sh >"$linux_log" 2>&1; then
    echo "gate: scripts/linux.sh took $((SECONDS - began)) s" >>"$linux_log"
  else
    echo "gate: FAIL at scripts/linux.sh after $((SECONDS - began)) s" >>"$linux_log"
  fi
) &
linux=$!
step scripts/swift-format.sh lint
step swift build
step swift test
step swift run typedhtml-lint Sources/TypedHTML Tests/AcceptanceTests
# Decision 31: LargePageTests' largest parts' debug frames, about twice what they take; an element's fields back in
# its struct, some 260 bytes a node, fail here.
step scripts/frame-sizes.sh --check productCard=6500 largePart=4200 totalsTable=2200
step scripts/release-trap.sh
step scripts/compile-fail.sh
step scripts/plugin.sh
wait "$linux"
cat "$linux_log"
grep -q '^gate: FAIL at scripts/linux.sh' "$linux_log" && failed+=("scripts/linux.sh")
rm -f "$linux_log"
if [ ${#failed[@]} -gt 0 ]; then
  printf 'GATE FAIL in %s s at: %s\n' "$((SECONDS - start))" "$(IFS=,; echo "${failed[*]}")"
  exit 1
fi
echo "GATE PASS in $((SECONDS - start)) s"
