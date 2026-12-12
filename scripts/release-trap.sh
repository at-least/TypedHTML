#!/usr/bin/env bash
# Decision 32: a trap names the site's line and the fix in an optimized build too. precondition prints nothing under
# -O (it traps with no message), so the traps call fatalError; an exit test runs debug and cannot see the difference.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product release-trap --quiet
bin=$(swift build -c release --show-bin-path)/release-trap
source=Sources/release-trap/main.swift
expect() {
  local trap=$1 message=$2 line stderr
  line=$(grep -n "// trap: $trap\$" "$source" | cut -d: -f1 || true)
  if [[ ! "$line" =~ ^[0-9]+$ ]]; then
    echo "release-trap: $source holds not one line ending // trap: $trap" >&2
    return 1
  fi
  if stderr=$("$bin" "$trap" 2>&1 >/dev/null); then
    echo "release-trap: $trap exited 0" >&2
    return 1
  fi
  local want="release_trap/main.swift:$line: Fatal error: $message"
  if [[ "$stderr" != *"$want"* ]]; then
    printf 'release-trap: %s printed\n%s\nwanting\n%s\n' "$trap" "$stderr" "$want" >&2
    return 1
  fi
}
expect require 'Hx confirm: Words " " are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in'
expect fail 'Hx confirming("Delete this job?"): this Hx already asks "Sure?": give the question once, and leave confirm: out of the Hx'
echo "release-trap: both traps name their line and message in a release build"
