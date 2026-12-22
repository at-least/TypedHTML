#!/usr/bin/env bash
# Decision 13: a program that imports TypedHTML alone links and runs. A debug build alone, as the optimizer takes calls
# of the C library away and adds none: .rounded() called round, trunc, floor, ceil and rint in debug, round in release,
# whose build takes several times as long.
set -euo pipefail
(($# == 0)) || {
  echo "link: unknown argument \"$1\"; usage: scripts/link.sh" >&2; exit 2
}
cd "$(dirname "$0")/.."
want='<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"><circle r="1.5"/></svg>'
build=(swift build --package-path Tests/LinkFixture --scratch-path .build/link-fixture)
if ! said=$("${build[@]}" 2>&1); then
  printf '%s\n' "$said" >&2
  if lacks=$(grep -F 'undefined reference' <<<"$said"); then
    printf '%s\n' "$lacks" >&2
    echo "link: a line of Sources/TypedHTML or Sources/AttributeRules calls the function the linker names above, of a C library that only a program's import of Foundation or Glibc links, as Double's .rounded() calls round: write that line without the call, as svgNumber in Sources/TypedHTML/SVG.swift is" >&2
  else
    echo "link: Tests/LinkFixture does not build: mend the errors above" >&2
  fi
  exit 1
fi
bin=$("${build[@]}" --show-bin-path)
got=$("$bin/Page") || {
  code=$?
  echo "link: $bin/Page was built and linked but exited $code: mend what it printed above" >&2
  exit 1
}
[[ $got == "$want" ]] || {
  echo "link: the program printed \"$got\", not \"$want\": mend the rendering in Sources/TypedHTML or, where the new output is meant, want in scripts/link.sh" >&2
  exit 1
}
echo "link: a program that imports TypedHTML alone links and runs"
