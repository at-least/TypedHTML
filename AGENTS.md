# TypedHTML

Decisions and their reasons are in `DESIGN.md`, numbered and cited across the repository: a new one takes the next
number, and a withdrawn one keeps its number with one line naming what replaced it. Every file but `README.md` is
written for agents.

## Commands

- `gate test` — the gate, `Gate/` on OneGate: OneGate's standard, the checks, and the test steps whose `reads` hold a
  change. Run once before a commit. `gate test --all` runs every step: for a stack of commits and before a tag. A step
  that comes to read another path has it added to its `reads` (`Gate/Sources/TypedHTMLGate/TypedHTMLPart.swift`).
- `gate passed [<commit>]` — before a tag: whether that commit passed every step on both lab and the mini, from the notes
  that `gate test --all --note` pushes on each.
- `gate format` — lays out every hand-written file as the standard has it.
- `swift run generate` — rewrites `Sources/TypedHTML/Elements.generated.swift`, `ARIA.generated.swift` and
  `Check.generated.swift` from `spec/`; `SVG.generated.swift` from `Sources/generate/SVGTable.swift`;
  `Sources/SourceRules/ElementNames.generated.swift`, the names `typedhtml-lint` counts, the part protocols it finds a
  part by, and the node protocols it refuses a site's own type; and
  `Sources/AttributeRules/AttributeNames.generated.swift`, each element's typed attribute names, which the library's
  refusal and the lint's literal refusal read through `AttributeRules`' functions; and prints what it leaves out. A change
  to a generated file is made in `Sources/generate` or `spec/` and then this; `GenerateTests` fails while one is stale.
- `swift run typedhtml-lint [--counts] [--parts-from <path>]... [--manifest <path> --target <name>] <path>...` —
  decision 40's body size and repeated shape rules, its consumer rules when given `--target`, decision 46's
  warnings-as-errors check of a target in its manifest and decision 47's refusal of a manifest's target without the
  plugin; the gate runs it on `Sources/TypedHTML` and
  `Tests/AcceptanceTests`. A consuming package runs it as the `TypedHTMLLint` build plugin on every build, configured
  by a `typedhtml-lint.txt` at its root.
- `scripts/plugin.sh` — builds `typedhtml-lint` alone and expects no TypedHTML built, then
  `Tests/testdata/PluginFixture`, a package using the plugin, and expects each refusal its sources plant as a compiler
  error, and none of what they plant to pass; the gate runs it, and `scripts/linux.sh` in the container.
- `scripts/frame-sizes.sh` — the debug test binary's largest stack frames; the gate runs it with `--check` and each
  budget of `LargePageTests`' largest parts (decision 31).
- `scripts/linux.sh` — the library cross-compiled with the Static Linux SDK, then the tests in Docker's `swift` image
  (decision 34); it needs the swift.org toolchain and the SDK it names, and Docker running.
- `swift test --filter AcceptanceTests` — the acceptance tests alone: in through what a site calls (an init, `render()`,
  `check()`), the result read back the same way; `SourceRulesTests` holds their imports to a site's. A test
  that needs an internal is a unit test, in another target. The lint's acceptance test is `scripts/plugin.sh`.
- `scripts/compile-fail.sh` — the refusals: each `Tests/CompileFail/*.swift` must fail with an error holding the text
  its first line names, and have its row in `docs/compile-errors.md`. A new refusal is added there before the code
  that makes it.

## On macOS

- The mini alone runs every step, in its checkout ~/projects/TypedHTML: the steps given `on: .macOS` in
  `Gate/Sources/TypedHTMLGate/TypedHTMLPart.swift` need its compiler, `xcrun`, the macOS toolchain and Docker (OrbStack).
  On lab `gate test` runs the rest and its last line names the steps it left, so a commit is gated by a run on the mini.
- From lab, an uncommitted change is gated by `git add -A`, as a diff leaves an untracked file out, and applying its
  `git diff --cached --binary` with `git apply --index` in the mini's checkout, first seen to be clean, level with
  origin/main and in no other's use; then this command. The diff is taken out again after it (`git apply --index -R`),
  and the checkout pulled once the commit is pushed.

  ```
  ssh mini 'cd ~/projects/TypedHTML && zsh -lc "gate test"'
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
- The last paragraph is the two trailers, `Gate: gate test on the mini: <its last line>` and `Untested: <what, or none>`,
  then the attribution line the agent's harness gives, if it gives one.
