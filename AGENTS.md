# TypedHTML

Decisions and their reasons are in `DESIGN.md`, numbered and cited across the repository: a new one takes the next
number, and a withdrawn one keeps its number with one line naming what replaced it. Every file but `README.md` is
written for agents.

## Commands

- `onegate test` — the gate, which `onegate.json` describes: OneGate's standard, the checks, and the test steps whose
  `reads` hold a change. Run once before a commit. A step that comes to read another path has it added to its `reads`
  there. `onegate test --all`, every step of the system it runs on, runs at a push to main: Linux's on GitHub's machine
  (`.github/workflows/gate.yml`; of the pushes that wait, the newest alone), macOS's on the mini, by its
  `onegate test-main`; and by hand but once before a tag.
- `onegate passed [<commit>]` — before a tag: whether that commit passed every step on both systems, from the notes
  those runs push. `gh run list --workflow gate.yml` lists the runs, and `git notes --ref=gate-failed show <commit>`,
  once `git fetch origin '+refs/notes/*:refs/notes/*'` has run, says what failed.
- `onegate format` — lays out every hand-written file as the standard has it.
- `swift run generate` — rewrites `Sources/TypedHTML/Elements.generated.swift`, `ARIA.generated.swift` and
  `Check.generated.swift` from `spec/`; `SVG.generated.swift` from `Sources/generate/SVGTable.swift`;
  `Sources/SourceRules/ElementNames.generated.swift`, the names `typedhtml-lint` counts, the part protocols it finds a
  part by, and the node protocols it refuses a site's own type; and
  `Sources/AttributeRules/AttributeNames.generated.swift`, each element's typed attribute names, which the library's
  refusal and the lint's literal refusal read through `AttributeRules`' functions; and prints what it leaves out. A change
  to a generated file is made in `Sources/generate` or `spec/` and then this; `GenerateTests` fails while one is stale.
- `swift run typedhtml-lint [--counts] [--parts-from <path>]... [--manifest <path> --target <name>] <path>...` —
  decision 40's body size and repeated shape rules, its consumer rules when given `--target`, decision 46's
  warnings-as-errors check of a target in its manifest, decision 47's refusal of a manifest's target without the
  plugin and decision 66's of a class no stylesheet of the target defines; the gate runs it on `Sources/TypedHTML` and
  `Tests/AcceptanceTests`. A consuming package runs it as the `TypedHTMLLint` build plugin on every build, configured
  by a `typedhtml-lint.txt` at its root.
- `scripts/plugin.sh` — builds `typedhtml-lint` alone and expects no TypedHTML built, then
  `Tests/testdata/PluginFixture`, a package using the plugin, and expects each refusal its sources plant as a compiler
  error, and none of what they plant to pass, and builds one target as its stylesheet changes; the gate runs it on both
  systems.
- `scripts/frame-sizes.sh` — the debug test binary's largest stack frames; the gate runs it with `--check` and each
  budget of `LargePageTests`' largest parts (decision 31).
- `scripts/link.sh` — on Linux, `Tests/LinkFixture`, a program that imports TypedHTML alone, linked and run
  (decision 13).
- `scripts/static-linux.sh` — on Linux, the library built with the Static Linux SDK for both processors (decision 34); it
  installs the SDK of the `swift` on PATH for the user where that is missing.
- `swift test --filter AcceptanceTests` — the acceptance tests alone: in through what a site calls (an init, `render()`,
  `check()`), the result read back the same way; `SourceRulesTests` holds their imports to a site's. A test
  that needs an internal is a unit test, in another target. The lint's acceptance test is `scripts/plugin.sh`.
- `scripts/compile-fail.sh` — the refusals: each `Tests/CompileFail/*.swift` must fail with an error holding the text
  its first line names, and have its row in `docs/compile-errors.md`. A new refusal is added there before the code
  that makes it.

## On macOS

- The steps with `"only-on": "macOS"` in `onegate.json` need Xcode's compiler and `xcrun`; those with `"only-on":
  "linux"` run on lab. `onegate test` runs its own system's and its last line names the steps it left. A change to what
  a step of macOS reads is gated on the mini, in its checkout ~/projects/TypedHTML, before its commit, any other on lab.
  A step left out that reads the change is named in the commit's `Untested:`, and the other system's run on main proves
  it.
- From lab, an uncommitted change is gated by `git add -A`, as a diff leaves an untracked file out, and applying its
  `git diff --cached --binary` with `git apply --index` in the mini's checkout, first seen to be clean, level with
  origin/main and in no other's use; then this command. The diff is taken out again after it (`git apply --index -R`),
  and the checkout pulled once the commit is pushed.

  ```
  ssh mini 'cd ~/projects/TypedHTML && zsh -lc "onegate test"'
  ```

  `ask-mini TypedHTML "<message>"` hands the work to a session there instead.
- A minimum system (`platforms`) is judged on macOS alone (decision 64): a build on lab says nothing of one, nor of a
  name too new for it.

## Commits

- One change per commit: a decision, a fix, or one refusal with its fixture. Unrelated changes ready together are
  separate commits, each gated by the one run on the tip.
- The message is prose, no bullet list. A new decision opens `Decision N: <the rule, one sentence>.`; anything else
  opens with the change in one sentence. Then why: what went wrong without it and where it was met (a site, a fixture,
  a test), then what now holds it (the test or fixture by name). A change to a decision's behavior corrects that
  decision's text in `DESIGN.md` in the same commit.
- The last paragraph is the two trailers, `Gate: onegate test on <lab or the mini>: <its last line>` and `Untested: <what, or none>`,
  then the attribution line the agent's harness gives, if it gives one.
