#!/usr/bin/env bash
# Decisions 15 and 45: the first error of each Tests/CompileFail/*.swift ends with the text its first line gives, the fix
# included; one whose error names no fix says why on its second line. What the error has before the text is not
# compared: an unavailable init's labels, which every new parameter changes.
set -euo pipefail
(($# == 0)) || {
  echo "compile-fail: unknown argument \"$1\"; usage: scripts/compile-fail.sh" >&2; exit 2
}
cd "$(dirname "$0")/.."
swift build --product TypedHTML >/dev/null
swift build --product SourceRules >/dev/null
bin=$(swift build --show-bin-path)
modules=$bin/Modules
[[ -d $modules ]] || modules=$bin
check() {
  snippet=$1
  want=$(sed -n '1s|^// error: ||p' "$snippet")
  if [[ -z $want ]]; then
    echo "$snippet: first line is not // error: <text>"
    return
  fi
  if got=$(swiftc -swift-version 6 -warnings-as-errors -typecheck -I "$modules" "$snippet" 2>&1); then
    echo "$snippet: compiled, want error: $want"
    return
  fi
  first=$(sed -nE '/^[^|]*:[0-9]+:[0-9]+: error: /{s///p;q;}' <<<"$got")
  # the name of the compiler's group of warnings, on one that is an error under warnings as errors
  first=$(sed -E 's/ \[#[A-Za-z]+\]$//' <<<"$first")
  if [[ -z $first ]]; then
    echo "$snippet: want error: $want; the compiler gave no error at a line of it:"
    echo "$got"
  elif [[ $first != *"$want" ]]; then
    echo "$snippet: its first error does not end with the text of its first line. The error: $first"
    echo "  the text: $want"
    echo "  write the text to the error's end if the error names the fix; else mend the refusal in Sources"
  fi
}
export -f check
export modules
snippets=(Tests/CompileFail/*.swift)
processors=$(getconf _NPROCESSORS_ONLN)
failures=$(printf '%s\0' "${snippets[@]}" | xargs -0 -P "$processors" -I {} bash -c 'check "$1"' _ {})
if [[ -n $failures ]]; then
  echo "$failures" >&2
  exit 1
fi
unnamed=$(grep -lE '^// names no fix: .' "${snippets[@]}" | sed -E 's|.*/(.*)\.swift|\1|' | paste -sd ' ' - || true)
echo "compile-fail: ${#snippets[@]} refusals held; the error names no fix, for the reason on the second line, of: ${unnamed:-none}"
