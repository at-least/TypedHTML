#!/usr/bin/env bash
# A frame is the sum of a function's `sub sp, sp, #…` in arm64 `objdump -d`, decision 31's method. --check holds every
# function of LargePageTests.swift that is no test, with the closures in it, to a budget: the one that names it, or
# each-other's, so a part added there or grown is held with no word here.
set -euo pipefail
cd "$(dirname "$0")/.."
refuse() {
  echo "frame-sizes: $1; usage: scripts/frame-sizes.sh [--check [<function>=<bytes>...] each-other=<bytes>]" >&2
  exit 2
}
pages=Tests/AcceptanceTests/LargePageTests.swift
check=
others=
if (($# > 0)); then
  [[ $1 == --check ]] || refuse "unknown argument \"$1\""
  shift
  check=1
  (($# > 0)) || refuse "\"--check\" with no budget after it"
  for budget in "$@"; do
    [[ $budget =~ ^([A-Za-z_][A-Za-z0-9_]*|each-other)=[1-9][0-9]*$ ]] || refuse "\"$budget\" is no <function>=<bytes>"
    [[ $budget != each-other=* ]] || others=${budget#*=}
  done
  [[ -n $others ]] || refuse "the budgets end with \"$budget\" and none is each-other=<bytes>, for the functions of $pages that no budget names"
fi
# Both streams, as SwiftPM writes the compiler's errors on one or the other by its build system.
said=$(swift build --build-tests 2>&1) || {
  printf '%s\n' "$said" >&2
  echo "frame-sizes: the tests do not build, so no frame was read: mend the errors above" >&2
  exit 1
}
binary=$(swift build --show-bin-path)/AcceptanceTests.xctest/Contents/MacOS/AcceptanceTests
frames=$(xcrun objdump -d --no-show-raw-insn "$binary" | awk '
  function hex(text,   n, i) {
    n = 0; text = tolower(substr(text, 3))
    for (i = 1; i <= length(text); i++) n = n * 16 + index("0123456789abcdef", substr(text, i, 1)) - 1
    return n
  }
  /^[0-9a-f]+ <.*>:$/ { name = $2; sub(/^</, "", name); sub(/>:$/, "", name); frame[name] += 0; next }
  /\tsub\tsp, sp, #/ {
    value = $0
    if (value ~ /; =0x/) { sub(/.*; =/, "", value) } else { sub(/.*sp, sp, #/, "", value) }
    sub(/[^0-9a-fx].*/, "", value)
    frame[name] += hex(value)
  }
  END { for (name in frame) print frame[name], name }' | sort -rn | xcrun swift-demangle --simplified)
if [[ -z $check ]]; then
  head -n 15 <<<"$frames"
  exit 0
fi
functions=$(sed -nE '/^@Test/d; s/^.*func ([A-Za-z_][A-Za-z0-9_]*)[(<].*/\1/p' "$pages")
[[ -n $functions ]] || {
  echo "frame-sizes: $pages declares no function that is no test, so nothing is held: name here the file that has the large pages' parts" >&2
  exit 1
}
failed=0
for budget in "$@"; do
  function=${budget%%=*}
  [[ $function == each-other ]] || grep -qx "$function" <<<"$functions" || {
    echo "frame-sizes: $pages declares no $function(), which the budget $budget is for: name the function it is now, or delete the budget" >&2
    failed=1
  }
done
while read -r function; do
  bytes=$others
  for budget in "$@"; do
    [[ $budget != "$function="* ]] || bytes=${budget#*=}
  done
  # The largest of the function and the closures in it ("closure #1 in productCard(_:)"), as frames has them in order.
  largest=$(awk -v name="$function" '{
    frame = $1; sub(/^[0-9]+ /, ""); at = index(" " $0, " " name "("); if (!at) at = index(" " $0, " " name "<")
    if (at) { print frame, $0; exit }
  }' <<<"$frames")
  frame=${largest%% *}
  if [[ -z $largest ]]; then
    echo "frame-sizes: no function $function() in $binary, though $pages declares it: see how swift-demangle writes it now" >&2
    failed=1
  elif ((frame > bytes)); then
    echo "frame-sizes: ${largest#* } takes $frame bytes of stack, over the budget of $bytes for $function(): an element holds one reference, and a part's content is its own function (decision 31)" >&2
    failed=1
  else
    echo "$function(): $frame bytes of stack, budget $bytes"
  fi
done <<<"$functions"
exit "$failed"
