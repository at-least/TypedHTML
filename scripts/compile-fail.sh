#!/usr/bin/env bash
# Decisions 15 and 45: the first error of each Tests/CompileFail/*.swift is the text its first line gives, the whole of
# it. Of a refusal of the library's own, the text begins after the compiler's "is unavailable: " or "is deprecated: ":
# what stands before that is an unavailable init's labels, which every new parameter changes. It is the library's own when
# a message: in Sources is that text; what Swift's own library makes unavailable is the compiler's error, whole. Such a
# fixture has the second line decision 45 asks for. The texts are those of Xcode's compiler, and Swift on Linux words an
# error of its own otherwise in places (decision 65).
set -euo pipefail
(($# == 0)) || {
  echo "compile-fail: unknown argument \"$1\"; usage: scripts/compile-fail.sh" >&2; exit 2
}
cd "$(dirname "$0")/.."
# Both streams, as SwiftPM writes the compiler's errors on one or the other by its build system.
for product in TypedHTML SourceRules; do
  said=$(swift build --product "$product" 2>&1) || {
    printf '%s\n' "$said" >&2
    echo "compile-fail: $product does not build, so no fixture was tried: mend the errors above" >&2
    exit 1
  }
done
bin=$(swift build --show-bin-path)
modules=$bin/Modules
[[ -d $modules ]] || modules=$bin
scratch=$(mktemp -d "${TMPDIR:-/tmp}/compile-fail.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
messages=$scratch/messages
grep -rhA1 'message:' Sources/TypedHTML Sources/SourceRules >"$messages" || {
  echo "compile-fail: Sources/TypedHTML and Sources/SourceRules hold no message: of an @available: look where the refusals are written now" >&2
  exit 1
}
mkdir "$scratch/failures"
# check <the fixture>: prints what is wrong with it, or nothing
check() {
  local snippet=$1 want note got first text literal
  want=$(sed -n '1s|^// error: ||p' "$snippet")
  note=$(sed -nE '2{/^\/\/ (plain|names no fix): ./p;}' "$snippet")
  if [[ -z $want ]]; then
    printf '%s: its first line is not "// error: <text>": write there the first error it draws\n' "$snippet"
    return
  fi
  if got=$(swiftc -swift-version 6 -warnings-as-errors -typecheck -I "$modules" "$snippet" 2>&1); then
    if [[ -n $note ]]; then
      printf '%s: it compiled, where the compiler'"'"'s own error is to be: %s\n  the compiler takes the call now: where that is right, delete the fixture; else look in Sources for the declaration that lets it through, an init, an overload or a conformance added since, and mend that\n' \
        "$snippet" "$want"
      return
    fi
    printf '%s: it compiled, where the error is to be: %s\n  look for that text in Sources: its declaration went, or takes another call than this one; put it back, or, where the call is right now, delete the fixture\n' \
      "$snippet" "$want"
    return
  fi
  first=$(sed -nE '/^[^|]*:[0-9]+:[0-9]+: error: /{s///p;q;}' <<<"$got")
  # the name of the compiler's group of warnings, on one that is an error under warnings as errors
  first=$(sed -E 's/ \[#[A-Za-z]+\]$//' <<<"$first")
  if [[ -z $first ]]; then
    printf '%s: the compiler failed and gave no error at a line of a file, where the error is to be: %s\n  the fault is not the fixture'"'"'s: look at what the compiler said, a module of %s it cannot read or a crash of its own:\n%s\n' \
      "$snippet" "$want" "$modules" "${got:-nothing, as one that was killed}"
    return
  fi
  text=${first#* is unavailable: }
  [[ $text != "$first" ]] || text=${first#* is deprecated: }
  # as the source writes it, in a literal
  literal=${text//\\/\\\\}
  literal=${literal//\"/\\\"}
  grep -qF -- "\"$literal\"" "$messages" || text=$first
  if [[ $text != "$want" ]]; then
    printf '%s: its first error is not the text of its first line. The error: %s\n  the text: %s\n  if this is the error on a Mac, whose compiler the texts are of (decision 65), and it is right, write as the first line: // error: %s\n  else mend the refusal in Sources\n' \
      "$snippet" "$first" "$want" "$text"
  elif [[ $text == "$first" && -z $note ]]; then
    printf '%s: its error is the compiler'"'"'s own, and its second line does not say what to do about it. The error: %s\n  write as its second line "// plain: <the change the error makes plain>", or "// names no fix: <why the library has no refusal that names it>"\n' \
      "$snippet" "$first"
  elif [[ $text != "$first" && -n $note ]]; then
    printf '%s: its error is a refusal of the library'"'"'s, which names its fix: delete its second line, %s\n' "$snippet" "$note"
  fi
}
export -f check
export modules messages scratch
snippets=(Tests/CompileFail/*.swift)
processors=$(getconf _NPROCESSORS_ONLN)
# A file for each fixture, as those that run side by side would write their lines between one another's.
printf '%s\0' "${snippets[@]}" | xargs -0 -P "$processors" -I {} bash -c 'check "$1" >"$scratch/failures/${1##*/}"' _ {}
failures=$(cat "$scratch/failures/"*)
if [[ -n $failures ]]; then
  echo "$failures" >&2
  exit 1
fi
unnamed=$(grep -lE '^// names no fix: .' "${snippets[@]}" | sed -E 's|.*/(.*)\.swift|\1|' | paste -sd ' ' - || true)
echo "compile-fail: ${#snippets[@]} refusals held; the error names no fix, for the reason on the second line, of: ${unnamed:-none}"
