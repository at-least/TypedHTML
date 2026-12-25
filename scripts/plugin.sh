#!/usr/bin/env bash
# Decision 40: a package using the plugin fails its build on an over-limit body (one over the limit, with the cut it
# names; one at the limit passes), on siblings of one shape, as the compiler's error, naming the part it finds, on a
# node of the site's own, on a literal check() would refuse and on a force unwrap, and reads the typedhtml-lint.txt
# beside its manifest; decision 46: on a target its manifest builds without warnings as errors, and not on one built
# with them; decision 47: on a target without the plugin, once a build, and not on one typedhtml-lint.txt names --unlinted;
# decision 59: only on a target whose dependencies reach TypedHTML, and on an --unlinted line naming one that does not.
# Decision 60: on a target reaching a kit (Tests/testdata/PluginKit, whose typedhtml-kit.txt names CardLint) without its plugin.
# Its manifest leaves Kit's Excluded.swift out, whose Div is therefore not the site's: Badge.swift's are TypedHTML's.
# Decision 66: on a class the target's stylesheet does not define, and, with no source changed, again when the stylesheet
# is built, loses a rule or gets it back, as it is an input of the command; on one that is missing, with what builds it.
# A target with no line for its classes is told the folder of the kit it reaches, as the path by which the line of
# another target finds a stylesheet in that folder.
# Decision 47: a snippet, which SwiftPM makes a target of and no manifest declares, is not told as one the reader missed
# (Tests/testdata/PluginSnippets).
# The tool itself builds without TypedHTML, refuses a file it reads that is missing or a folder at its path, and follows
# links; the plugin leaves a config that is a folder (Tests/testdata/PluginFolder) to the tool, and stops at a list of its
# own that it cannot read.
set -euo pipefail
(($# == 0)) || {
  echo "plugin: unknown argument \"$1\"; usage: scripts/plugin.sh" >&2; exit 2
}
cd -P "$(dirname "$0")/.."
fixture="Tests/testdata/PluginFixture"
# Decision 40: the tool the plugin builds for the host shares the name rules through AttributeRules, not TypedHTML.
# A fresh path, so a module left by an earlier build is not read as this one.
rm -rf .build/lint-only
# Both streams, as SwiftPM writes the compiler's errors on one or the other by its build system.
said=$(swift build --product typedhtml-lint --scratch-path .build/lint-only 2>&1) || {
  printf '%s\n' "$said" >&2
  echo "plugin: typedhtml-lint does not build, so nothing was linted: mend the errors above" >&2
  exit 1
}
library=$(find .build/lint-only -name 'TypedHTML.swiftmodule')
if [[ -n $library ]]; then
  echo "plugin: building typedhtml-lint built TypedHTML: depend on AttributeRules for what the lint shares" >&2
  exit 1
fi
lint=$(swift build --product typedhtml-lint --scratch-path .build/lint-only --show-bin-path)/typedhtml-lint
odd=$(mktemp -d "${TMPDIR:-/tmp}/plugin-odd.XXXXXX")
trap 'rm -rf "$odd"' EXIT
mkdir "$odd/typedhtml-lint.txt"
touch "$odd/Package.swift"
# refuse <the exit status> <what it says> <the tool's arguments>…
refuse() {
  local status=$1 want=$2 said code=0
  shift 2
  said=$("$lint" "$@" 2>&1 >/dev/null) || code=$?
  [[ $code == "$status" && $said == "$want" ]] || {
    echo "plugin: typedhtml-lint $* exited $code saying \"${said//$'\n'/; }\", not $status saying \"$want\"" >&2
    exit 1
  }
}
refuse 2 "typedhtml-lint: $odd/Missing.swift: no such file or directory" "$odd/Missing.swift"
refuse 2 "typedhtml-lint: $odd/None.swift: no such file or directory" \
  "$odd/Package.swift" --manifest "$odd/None.swift" --target Site
refuse 2 "typedhtml-lint: $odd/typedhtml-lint.txt: a folder, where a file is read" \
  "$odd/Package.swift" --manifest "$odd/Package.swift" --target Site
# A link is read as what it leads to: a folder's files are read through it, but not those of a folder it stands in, and a
# stylesheet's that leads nowhere is one not built yet.
mkdir -p "$odd/kept" "$odd/site/Sources"
printf 'func page() -> P {\n  P(children: [%s])\n}\n' "$(printf 'Br(), %.0s' {1..100})" >"$odd/kept/Page.swift"
ln -s ../../kept "$odd/site/Sources/linked"
ln -s . "$odd/site/Sources/itself"
over="error: page builds 101 elements in one body (limit 100): split it into parts, each its own function"
refuse 1 "$odd/site/Sources/linked/Page.swift:1: $over" "$odd/site/Sources"
ln -s "$odd/site/Sources" "$odd/sources"
refuse 1 "$odd/sources/linked/Page.swift:1: $over" "$odd/sources"
cat >"$odd/site/Package.swift" <<'EOS'
let package = Package(
  name: "site",
  targets: [
    .target(
      name: "Site", swiftSettings: [.treatAllWarnings(as: .error)],
      plugins: [.plugin(name: "TypedHTMLLint", package: "typed-html")])
  ])
EOS
echo "--stylesheet Site: site.css, built by npm run css" >"$odd/site/typedhtml-lint.txt"
ln -s built.css "$odd/site/site.css"
echo 'let card = P(class: ["card"], children: [])' >"$odd/site/Card.swift"
refuse 1 "$odd/site/typedhtml-lint.txt:1: error: --stylesheet Site: no file is at site.css: run npm run css, which builds it, and build again" \
  "$odd/site/Card.swift" --manifest "$odd/site/Package.swift" --target Site
# A config that is a link leading nowhere is not one that is not there: its lines would be left out with nothing said.
rm "$odd/site/typedhtml-lint.txt"
ln -s kept.txt "$odd/site/typedhtml-lint.txt"
refuse 2 "typedhtml-lint: $odd/site/typedhtml-lint.txt: a link to kept.txt, where nothing is: put back what it led to, or delete the link" \
  "$odd/Package.swift" --manifest "$odd/site/Package.swift" --target Site
# build <a package> <its scratch folder> <the target>: leaves in said all that the build printed, and in code how it ended.
# Both streams, as SwiftPM writes what a build refuses on one or the other by its build system; each in a file of its
# own, as in one pipe a progress line was once written inside a diagnostic line.
build() {
  code=0
  swift build --package-path "$1" --scratch-path ".build/$2" --target "$3" >"$odd/out" 2>"$odd/err" || code=$?
  said=$(<"$odd/out")$'\n'$(<"$odd/err")
}
# The plugin leaves a config it cannot read to the tool, which says why; the fixture's typedhtml-lint.txt is a folder.
folder="Tests/testdata/PluginFolder"
build "$folder" plugin-folder Site
grep -qxF "typedhtml-lint: $PWD/$folder/typedhtml-lint.txt: a folder, where a file is read" <<<"$said" || {
  cut -c1-400 <<<"$said" >&2
  echo "plugin: the build of $folder did not say that its typedhtml-lint.txt is a folder" >&2
  exit 1
}
[[ $code != 0 ]] || {
  echo "plugin: the build of $folder passed, where its typedhtml-lint.txt is a folder: a refusal of typedhtml-lint ends it with a status that is not 0" >&2
  exit 1
}
# kept <the output of a build>: writes it to a file that outlives the run, and prints its path
kept() {
  local log
  log=$(mktemp "${TMPDIR:-/tmp}/plugin-fixture-build.XXXXXX")
  printf '%s\n' "$1" >"$log"
  echo "$log"
}
# compare <what was built> <how it ended> <what it printed> <each refusal wanted, its path from the repository's root>…
# The build says these refusals and no other, each once. Read is every line with "error:" but the two that the build tool
# ends a failed build with, so a refusal told with another path, or with none, is one not wanted. awk and not grep, which
# ends the script here where a build that was killed wrote no such line.
compare() {
  local built=$1 ended=$2 output=$3 said wanted missing extra log
  shift 3
  said=$(awk '/error:/ && !/^error: Build failed$/ && !/^error: CustomTask .* failed with a nonzero exit code/' <<<"$output" | LC_ALL=C sort)
  wanted=
  (($# == 0)) || wanted=$(printf '%s\n' "${@/#/$PWD/}" | LC_ALL=C sort)
  [[ $said != "$wanted" ]] || return 0
  log=$(kept "$output")
  missing=$(LC_ALL=C comm -23 <(echo "$wanted") <(echo "$said") | sed '/^$/d; s/^/not said: /')
  extra=$(LC_ALL=C comm -13 <(echo "$wanted") <(echo "$said") | sed '/^$/d; s/^/not wanted, or said twice: /')
  {
    [[ -z $missing ]] || printf '%s\n  look at the rule that says it, in Sources/SourceRules, or its text in Sources/AttributeRules: it lets the line of the fixture pass, or says it otherwise; where the new words are meant, write them in scripts/plugin.sh\n' "$missing"
    [[ -z $extra ]] || printf '%s\n  look at the rule that says it, in Sources/SourceRules: it refuses a line that is right, or says one refusal twice; where the refusal is meant, add it to those scripts/plugin.sh wants of this build; where it is a line the build tool ends with, leave it out in compare\n' "$extra"
    echo "plugin: $built ($ended) did not say the refusals wanted, for the lines above; its whole output is $log"
  } >&2
  exit 1
}
# One build a target: under Linux's SwiftPM a build stops at the first target that fails, before the next one's lint.
out=
exits=
for target in Site Settled; do
  build "$fixture" plugin-fixture "$target"
  if [[ $code == 0 ]]; then
    echo "plugin: the fixture's $target built, where it holds refusals" >&2
    exit 1
  fi
  out+=$said$'\n'
  exits+="${exits:+, }$target's build exited $code"
done
want=(
  "$fixture/Sources/Site/Page.swift:5: error: page builds 120 elements in one body (limit 100): split it into parts, each its own function (see $PWD/$fixture/Sources/Kit/Card.swift:3)"
  "$fixture/Sources/Site/Badge.swift:4: error: Badge conforms to Phrasing, whose content check() cannot see: conform to FlowPart (or PhrasingPart) and give its content"
  "$fixture/Sources/Site/Badge.swift:9: error: Class \"badge wide\": a Class is one class name; write each as its own value, as in [\"card\", \"wide\"]"
  "$fixture/Sources/Site/Cut.swift:4: error: cut builds 101 elements in one body (limit 100): move the Ul at line 96 (11 elements, class \"job-list\") into a part, e.g. JobList (see $PWD/$fixture/Sources/Kit/Card.swift:3)"
  "$fixture/Sources/Site/Shapes.swift:6: error: 3 siblings at lines 6–8 have one shape (Li(A)): write one part and map an array of their values (see $PWD/$fixture/Sources/Kit/Card.swift:3)"
  "$fixture/Sources/Site/Badge.swift:15: error: ID \"two words\": an id is one token, not empty and without whitespace; write it as one word such as \"email-field\"; an id made of a row's key is (\"row-\" as ID).extended(byKey: key)"
  "$fixture/Sources/Site/Badge.swift:16: error: DataAttribute name \"Wide\": give the part after data-, in lowercase ASCII letters, digits, \"-\", \"_\" or \".\""
  "$fixture/Sources/Site/Badge.swift:17: error: Div's attributes give title, which TypedHTML decides for Div: pass it as title:"
  "$fixture/Sources/Site/Badge.swift:24: error: a force unwrap (!): it ends the server's process on a value it did not expect, and every request with it: unwrap with if let or ?? (Words(text) ?? \"what shows when it is blank\"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text), cast with as?, and catch a throw (TypedHTML's decision 53)"
  "$fixture/Sources/Site/Badge.swift:29: error: unsafe: a page handles no pointer, and strict memory safety only asks that one be marked: use the safe API (an Array, a String's utf8, a Span), or exclude a file that must, as --exclude <path>=<reason> in typedhtml-lint.txt (TypedHTML's decision 56)"
  "$fixture/Sources/Site/Badge.swift:34: error: Class \"job-lst\": no selector of site.css or ../PluginKit/cards.css names it: it is misspelt (the nearest there is \"job-list\"), or new, its rule to be written there (never in a stylesheet a kit ships: write it in a stylesheet of your own package, with a line of its own, --stylesheet Site: <path>), or a mark no rule reads: delete it, or write what a script or a test finds the element by as an id: or a dataset: attribute; a class a script styles has its rule in a stylesheet typedhtml-lint.txt names"
  "$fixture/Sources/Settled/Settled.swift:5: error: Class \"two words\": a Class is one class name; write each as its own value, as in [\"card\", \"wide\"]"
  "$fixture/Sources/Settled/Settled.swift:5: error: target Settled writes classes (1) and no line of typedhtml-lint.txt names the stylesheet that defines them: add --stylesheet Settled: <path>, built by <command> (the path alone for a stylesheet written by hand), or --unstyled Settled: <why no stylesheet defines them>; a stylesheet a kit ships is named by its path alone, in the kit's folder as this build has it (a plain swift build has a checkout in .build/checkouts, Xcode and --scratch-path elsewhere): for pluginkit, --stylesheet Settled: ../PluginKit/<path in the kit>; which stylesheet of a kit the pages load is not known here: look in the kit's README"
  "$fixture/Package.swift:9: error: target Kit builds without the TypedHTMLLint plugin: add .plugin(name: \"TypedHTMLLint\", package: \"TypedHTML\") to its plugins:, or name it in typedhtml-lint.txt as --unlinted Kit: <why it builds no page>"
  "$fixture/typedhtml-lint.txt:2: error: --unlinted Tool: Tool's dependencies do not reach TypedHTML, so it builds no page and is not judged; delete this line"
  "$fixture/Package.swift:11: error: target Site depends on pluginkit, whose kit is checked by its CardLint plugin: add .plugin(name: \"CardLint\", package: \"pluginkit\") to its plugins: (or, where the manifest gives that dependency a name: of its own, that name as the package:)"
  "$fixture/Package.swift:11: error: target Site must build with warnings as errors (swiftSettings: [.treatAllWarnings(as: .error)]): some of TypedHTML's refusals (a Words in a String interpolation) are only warnings"
)
# Site's run alone refuses Kit, as the first target applying the plugin (decision 47), and what the fixture has to pass, as a
# comment there or typedhtml-lint.txt says, is in no line.
compare "the build of the fixture's Site and Settled" "$exits" "$out" "${want[@]}"
# The stylesheet is in a folder git ignores. No source changes between these builds.
sheet="$fixture/.build/styled.css"
mkdir -p "$(dirname "$sheet")"
# styled <what the stylesheet is> <the one refusal the build must say, or nothing where it must pass>
# It leaves in said what build does, the tool's summary with it.
styled() {
  local log
  build "$fixture" plugin-fixture Styled
  compare "the build of the fixture's Styled with its stylesheet $1" "its build exited $code" "$said" \
    ${2:+"$fixture/$2"}
  if [[ -z $2 && $code != 0 ]]; then
    log=$(kept "$said")
    echo "plugin: the build of the fixture's Styled with its stylesheet $1 exited $code, where it had to pass, and says no refusal; its whole output is $log" >&2
    echo "  look at the end of that output for what stopped it: a status over 128 is a build that was killed, and any other the build tool's own failure or one of typedhtml-lint that names no line" >&2
    exit 1
  elif [[ -n $2 && $code == 0 ]]; then
    log=$(kept "$said")
    echo "plugin: the build of the fixture's Styled with its stylesheet $1 said its refusal and passed, where it had to fail; its whole output is $log" >&2
    echo "  look at the status Sources/typedhtml-lint/main.swift ends with where it found something, and at the command Plugins/TypedHTMLLint makes of it" >&2
    exit 1
  fi
}
rm -f "$sheet"
styled "missing" "typedhtml-lint.txt:6: error: --stylesheet Styled: no file is at .build/styled.css: run scripts/plugin.sh, which builds it, and build again"
printf '.card{margin:0}.wide{width:100%%}' >"$sheet"
styled "built" ""
printf '.card{margin:0}' >"$sheet"
styled "without .wide" "Sources/Styled/Styled.swift:5: error: Class \"wide\": no selector of .build/styled.css names it: if it is new, run scripts/plugin.sh and build again; if it is refused again, it is misspelt (none there is near it), or a mark no rule reads: delete it, or write what a script or a test finds the element by as an id: or a dataset: attribute; a class a script styles has its rule in a stylesheet typedhtml-lint.txt names"
printf '.card{margin:0}.wide{width:100%%}' >"$sheet"
styled "whole again" ""
# The list of files the plugin writes is an input too, so one written at each build would run the lint at each.
ran="typedhtml-lint: 1 files, largest body"
grep -qF "$ran" <<<"$said" || {
  echo "plugin: the build of a changed stylesheet prints no \"$ran\", the tool's summary, by which the next check knows a run" >&2
  exit 1
}
styled "as it was" ""
grep -qF "$ran" <<<"$said" && {
  echo "plugin: a build of Styled with nothing changed ran typedhtml-lint again: an input of its command is written at each build" >&2
  exit 1
}
# The plugin writes that list anew where it holds something else, bytes that are no UTF-8 too, and stops where it is there
# and cannot be read, before the tool is run on it.
list=$(find .build/plugin-fixture -path '*/Styled/*' -name parts-from.txt)
[[ -f $list ]] || {
  echo "plugin: not one parts-from.txt of the target Styled is under .build/plugin-fixture, but \"$list\": look at where Plugins/TypedHTMLLint writes it" >&2
  exit 1
}
trap 'rm -rf "$odd" "$list"' EXIT
cp "$list" "$odd/list"
printf '\377\n' >"$list"
styled "whole and its list of files no UTF-8" ""
cmp "$list" "$odd/list" >&2 || {
  echo "plugin: the plugin left a parts-from.txt that is no UTF-8 as it was: compare its bytes in Plugins/TypedHTMLLint" >&2
  exit 1
}
unread=", and a list that cannot be read stopped the plugin"
if ((EUID == 0)); then
  unread="; not run: a list that cannot be read, as root reads every file"
else
  chmod 0 "$list"
  build "$fixture" plugin-fixture Styled
  if [[ $code == 0 || $said != *parts-from.txt* || $said == *"parts-from.txt: cannot be read"* ]]; then
    log=$(kept "$said")
    echo "plugin: the build of Styled exited $code with a parts-from.txt that cannot be read, where the plugin had to stop with the system's words that name it, before typedhtml-lint ran; its whole output is $log" >&2
    echo "  look at how Plugins/TypedHTMLLint reads the file: with try, where it exists" >&2
    exit 1
  fi
fi
# In the scratch folder of another package, whose TypedHTML is this one's. The lint runs where its input is newer.
snippets="Tests/testdata/PluginSnippets"
touch "$snippets/Package.swift"
build "$snippets" plugin-folder Site
summary="$(grep -F "typedhtml-lint: 1 files, largest body" <<<"$said" || true)"
[[ $code == 0 && $summary == *", limit 100; 1 targets judged for the plugin (Site); target Site builds with warnings as errors" ]] || {
  log=$(kept "$said")
  echo "plugin: the build of $snippets exited $code, its lint's summary \"$summary\", where between the limit and target Site's settings stands that Site alone was judged; its whole output is $log" >&2
  echo "  look at the targets Plugins/TypedHTMLLint names in --uses-typedhtml and --reaches: a snippet is none of them" >&2
  exit 1
}
echo "plugin: the fixture's builds said each of the ${#want[@]} refusals wanted once and no other; Styled was refused with its stylesheet missing and without a rule, and built with it whole; the build of a package with a snippet told of no target missed; a list of files that is no UTF-8 was written anew$unread"
