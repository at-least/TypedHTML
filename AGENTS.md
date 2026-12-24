# TypedHTML

Decisions and their reasons are in `DESIGN.md`, numbered and cited across the repository: a new one takes the next
number, and a withdrawn one keeps its number with one line naming what replaced it. Every file but `README.md` is
written for agents.

## Commands

- `one-gate test` — the gate, which `one-gate.json` describes: OneGate's standard, the checks, and the test steps whose
  `reads` hold a change. Run once before a commit. A step that comes to read another path has it added to its `reads`
  there. `one-gate test --all`, every step of the system it runs on, runs at a push to main: Linux's on GitHub's machine
  (`.github/workflows/gate.yml`; of the pushes that wait, the newest alone), macOS's on a Mac, by its
  `one-gate test-main`; and by hand but once before a tag.
- `one-gate passed [<commit>]` — before a tag: whether that commit passed every step on both systems, from the notes
  those runs push. `gh run list --workflow gate.yml` lists the runs, and `git notes --ref=gate-failed show <commit>`,
  once `git fetch origin '+refs/notes/*:refs/notes/*'` has run, says what failed.
- `one-gate format` — lays out every hand-written file as the standard has it.
- `swift run generate` — rewrites each `*.generated.swift` under `Sources` from `spec/` and the tables in
  `Sources/generate`, printing each file it wrote and what it leaves out; a file's first lines say what it is made from.
  A change to a generated file is made in `Sources/generate` or `spec/` and then this; `GenerateTests`
  fails while one is stale.
- `swift run typedhtml-lint <path>...` (in `Sources/SourceRules/Lint.swift`, `usageLine` has the options of a run by
  hand, and `optionValues` each that takes a value, the plugin's own too) — decision 40's body size and repeated shape
  rules, its consumer rules when given `--target`, decision 46's warnings-as-errors check of a target in its manifest,
  decision 47's refusal of a manifest's target without the plugin and decision 66's of a class no stylesheet of the
  target defines; `one-gate.json`'s step `body-sizes` runs it on this repository. A consuming package runs it as the
  `TypedHTMLLint` build plugin on every build, configured by a `typedhtml-lint.txt` at its root.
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
- `scripts/oldest-swift.sh` — on Linux, a small site that depends on this checkout's last commit, built and run with the
  oldest Swift that `Package.swift` takes, in that Swift's container, by the command its first lines give (decision 65).
  No step of the gate: GitHub's machine runs it at a push to main. Before a tag, `gh run list --workflow
  oldest-swift.yml` says whether that commit passed.
- `swift test --filter AcceptanceTests` — the acceptance tests alone: in through what a site calls (an init, `render()`,
  `check()`), the result read back the same way; `SourceRulesTests` holds their imports to a site's. A test
  that needs an internal is a unit test, in another target. The lint's acceptance test is `scripts/plugin.sh`;
  what the built tool does with files it cannot use, and the memory of a run, are `ToolTests`' in `SourceRulesTests`.
- `scripts/compile-fail.sh` — the refusals: the first error of each `Tests/CompileFail/*.swift` must be the text its
  first line gives, and one whose error is the compiler's own has the second line that decision 45 describes. A new
  refusal is added there before the code that makes it.

## On macOS

- The repository is developed on Linux, by fleet jobs or in a checkout there. `one-gate test` runs its own system's
  steps, and its last line names those it leaves.
- `on-mini <program> …`, called in a checkout, runs the program on a Mac on what that checkout holds and gives back its
  output and status. `on-mini one-gate test` is macOS's half of the gate.
- A branch whose change is read by a step of macOS alone (`"only-on": "macOS"` in `one-gate.json`) has that half run
  before it lands, by who lands it. Until then the commit's `Untested:` names each such step.
- A minimum system (`platforms`) is judged on macOS alone (decision 64): a build on Linux says nothing of one, nor of
  a name too new for it.

## Commits

- One change per commit: a decision, a fix, or one refusal with its fixture. Unrelated changes ready together are
  separate commits, each gated by the one run on the tip.
- The message is prose, no bullet list. A new decision opens `Decision N: <the rule, one sentence>.`; anything else
  opens with the change in one sentence. Then why: what went wrong without it and where it was met (a site, a fixture,
  a test), then what now holds it (the test or fixture by name). A change to a decision's behavior corrects that
  decision's text in `DESIGN.md` in the same commit.
- The last paragraph is the two trailers, `Gate: one-gate test on <Linux or a Mac>: <its last line>` and
  `Untested: <what, or none>`, then the attribution line the agent's harness gives, if it gives one.
