#!/usr/bin/env bash
# A frame is the sum of a function's `sub sp, sp, #…` in arm64 `objdump -d`, decision 31's method.
set -euo pipefail
cd "$(dirname "$0")/.."
refuse() {
  echo "frame-sizes: $1; usage: scripts/frame-sizes.sh [--check <function>=<bytes>...]" >&2
  exit 2
}
check=
if (($# > 0)); then
  [[ $1 == --check ]] || refuse "unknown argument \"$1\""
  shift
  check=1
  (($# > 0)) || refuse "\"--check\" with no budget after it"
  for budget in "$@"; do
    [[ $budget =~ ^[A-Za-z_][A-Za-z0-9_]*=[1-9][0-9]*$ ]] || refuse "\"$budget\" is no <function>=<bytes>"
  done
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
  /^[0-9a-f]+ <.*>:$/ { name = $2; sub(/^</, "", name); sub(/>:$/, "", name); next }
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
failed=0
for budget in "$@"; do
  function=${budget%%=*}
  bytes=${budget#*=}
  frame=$(awk -v prefix="$function(" 'index($2, prefix) == 1 { print $1; exit }' <<<"$frames")
  if [[ -z $frame ]]; then
    echo "frame-sizes: no function $function() in AcceptanceTests" >&2
    failed=1
  elif ((frame > bytes)); then
    echo "frame-sizes: $function() takes $frame bytes of stack, over its budget of $bytes: an element holds one reference, and a part's content is its own function (decision 31)" >&2
    failed=1
  else
    echo "$function(): $frame bytes of stack, budget $bytes"
  fi
done
exit "$failed"
