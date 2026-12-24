#!/usr/bin/env bash
# Decisions 15 and 45: the first error of each Tests/CompileFail/*.swift is the text its first line gives, the whole of
# it. Of a refusal of the library's own, the text begins after the compiler's "is unavailable: " or "is deprecated: ":
# what stands before that is an unavailable init's labels, which every new parameter changes. An error in the compiler's
# own words has a second line in its fixture: "// plain: " with the change that the error makes plain, or
# "// names no fix: " with the reason. The texts are those of Xcode's compiler, and Swift on Linux words an error of its
# own otherwise in places (decision 65).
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
  note=$(sed -nE '2{/^\/\/ (plain|names no fix): ./p;}' "$snippet")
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
  text=${first#* is unavailable: }
  [[ $text != "$first" ]] || text=${first#* is deprecated: }
  if [[ -z $first ]]; then
    echo "$snippet: want error: $want; the compiler gave no error at a line of it:"
    echo "$got"
  elif [[ $text != "$want" ]]; then
    echo "$snippet: its first error is not the text of its first line. The error: $first"
    echo "  the text: $want"
    echo "  if this is the error on a Mac, whose compiler the texts are of (decision 65), and it is right, write as the first line: // error: $text"
    echo "  else mend the refusal in Sources"
  elif [[ $text == "$first" && -z $note ]]; then
    echo "$snippet: its error is the compiler's own, and its second line does not say what to do about it. The error: $first"
    echo "  write as its second line \"// plain: <the change the error makes plain>\", or \"// names no fix: <why the library has no refusal that names it>\""
  elif [[ $text != "$first" && -n $note ]]; then
    echo "$snippet: its error is a refusal of the library's, which names its fix: delete its second line, $note"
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
