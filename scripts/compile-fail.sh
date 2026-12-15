#!/usr/bin/env bash
# Decision 15. A fixture names an unavailable init's message without the init's labels, which every new parameter
# changes.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build --product TypedHTML >/dev/null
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
  # without the compiler's excerpt of the source, which may quote the first line and so hold any text wanted
  errors=$(grep -vE '^ *[0-9]+ \|' <<<"$got" | grep 'error: ' || true)
  if [[ $errors != *"$want"* ]]; then
    echo "$snippet: want error: $want; got:"
    if [[ -n $errors ]]; then
      sort -u <<<"$errors"
    else
      # the compiler did not run: each line named, as the gate reports this script's lines by the fixture's path
      echo "$snippet: ${got//$'\n'/$'\n'$snippet: }"
    fi
  fi
}
export -f check
export modules
snippets=(Tests/CompileFail/*.swift)
processors=$(getconf _NPROCESSORS_ONLN)
failures=$(printf '%s\0' "${snippets[@]}" | xargs -0 -P "$processors" -I {} bash -c 'check "$1"' _ {})
# Decision 45: each refusal is a row of the table of mistakes.
for snippet in "${snippets[@]}"; do
  name=$(basename "$snippet" .swift)
  [[ $name =~ ^[a-z0-9-]+$ ]] ||
    failures+=$'\n'"$snippet: name it in lowercase letters, digits and -"
  grep -q "^| $name |" docs/compile-errors.md ||
    failures+=$'\n'"$snippet: no row in docs/compile-errors.md"
done
# Decision 45: the counts above the table are the table's.
rows=$(grep -E '^\| [a-z0-9-]+ \|' docs/compile-errors.md || true)
count() { grep -c -- "$1" <<<"$2" || true; }
first8=$(head -n 8 <<<"$rows")
total=$(count . "$rows")
before=$(count '| yes →' "$rows")
now=$(count '→ yes |' "$rows")
before8=$(count '| yes →' "$first8")
now8=$(count '→ yes |' "$first8")
((total > 0)) || failures+=$'\n'"docs/compile-errors.md: no table rows of the form | <mistake> | …"
counts="Named the fix: $before of $total before, $now of $total now; of the prototype's 8 (the first 8 rows),"
counts+=" $before8 before and $now8 now."
text=$(tr '\n' ' ' <docs/compile-errors.md)
[[ $text == *"$counts"* ]] ||
  failures+=$'\n'"docs/compile-errors.md: its counts are not its table's; write: $counts"
failures=${failures#$'\n'}
if [[ -n $failures ]]; then
  echo "$failures" >&2
  exit 1
fi
echo "compile-fail: ${#snippets[@]} refusals held"
