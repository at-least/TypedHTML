public import OneGate

/// The library and what it is built from.
private let library = ["Package.swift", "Sources/AttributeRules", "Sources/TypedHTML"]

/// What each test target reads: what it links, its own files, and the files of the repository its tests open.
let testReads: [String: [String]] = [
  // ReadmeTests compare README.md's example and refusal with the library's
  "AcceptanceTests": library + ["Tests/AcceptanceTests", "README.md"],
  // the generated files, in Sources, against what the generator writes from spec
  "GenerateTests": ["Package.swift", "Sources", "Tests/GenerateTests", "spec"],
  // the rules over the sources, the plugin, the acceptance tests and a fixture's page; README.md's lint lines;
  // spec/htmx's inherited attributes
  "SourceRulesTests": ["Package.swift", "Sources", "Plugins", "Tests", "README.md", "spec"],
]

/// What a line of a failed script's own report holds, beside a compiler's and a test's. linux.sh's `linux:` is no mark:
/// the script's own lines alone would then be picked, hiding what Docker said when it did not run.
let scriptMarks =
  failureMarks + ["Tests/CompileFail/", "docs/compile-errors.md", "plugin: ", "frame-sizes: "]

/// A step of the mini alone, declared on every system, so another one compiles it and says that it left it.
struct MacOSStep: Sendable {
  let name: String
  let reads: [String]
  let work: @Sendable (Steps) throws -> Void
}

let macOSSteps = [
  // reads arm64 code by xcrun. The budgets are about twice what LargePageTests' largest parts' debug frames take; an
  // element's fields back in its struct, some 260 bytes a node, fail here (decision 31)
  MacOSStep(
    name: "frame-sizes", reads: library + ["Tests/AcceptanceTests", "scripts/frame-sizes.sh"]
  ) { steps in
    let output = try passing(
      [
        "scripts/frame-sizes.sh", "--check", "productCard=6500", "largePart=4200",
        "totalsTable=2200",
      ],
      marks: scriptMarks,
      fix: "keep an element's fields in its one reference, and a part's content in its own function"
    )
    steps.say(output.split(separator: "\n").joined(separator: "; "))
  },
  // its texts are those of the mini's compiler (decision 65)
  MacOSStep(
    name: "compile-fail",
    reads: library + [
      "Tests/CompileFail", "docs/compile-errors.md", "scripts/compile-fail.sh",
    ]
  ) { _ in
    try passing(
      ["scripts/compile-fail.sh"],
      marks: scriptMarks,
      fix: "a refusal's text moved, or a row or a count of docs/compile-errors.md is wrong")
  },
  // the macOS toolchain cross-compiles, and Docker runs the tests (decision 34)
  MacOSStep(
    name: "linux",
    reads: [
      "Package.swift", "Sources", "Plugins", "Tests", "README.md", "spec", "scripts/linux.sh",
      "scripts/plugin.sh",
    ]
  ) { steps in
    let output = try passing(
      ["scripts/linux.sh"],
      marks: scriptMarks,
      fix: "the library does not cross-compile, or the tests fail in Docker's swift image")
    for line in output.split(separator: "\n") where line.contains("tests passed in") {
      steps.say(String(line))
    }
  },
]

public let typedHTML = Part("typedhtml") { (steps) throws(PartStopped) in
  try steps.check("build") {
    try passing(
      ["swift", "build", "--build-tests"],
      fix: "the package does not build: mend the errors above")
  }
  let targets = try steps.check("test-list") { try testTargets(swiftTests(package: ".")) }
  try steps.check("body-sizes") {
    try passing(
      [
        "swift", "run", "--skip-build", "typedhtml-lint", "Sources/TypedHTML",
        "Tests/AcceptanceTests",
      ],
      fix: "split each body typedhtml-lint names above as its line says (decision 40)")
  }

  for (target, count, reads) in targets {
    try steps.step(target, reads: reads) {
      let (end, output) = try attempt([
        "swift", "test", "--skip-build", "--filter", "^\(target)\\.",
      ])
      try refuseSwiftTestsOtherThan([target: count], end: end, output: output)
      steps.say("\(target): \(count) tests ran")
    }
  }
  try steps.step(
    "plugin",
    reads: ["Package.swift", "Sources", "Plugins", "Tests/testdata", "scripts/plugin.sh"]
  ) {
    try passing(
      ["scripts/plugin.sh"],
      marks: scriptMarks,
      fix: "the lint plugin does not refuse what Tests/testdata plants, or refuses more")
  }
  #if os(macOS)
    for step in macOSSteps {
      try steps.step(step.name, reads: step.reads) { try step.work(steps) }
    }
  #else
    steps.say(
      "\(macOSSteps.map(\.name).joined(separator: ", ")) not run: they need macOS; run gate test on the mini "
        + "(AGENTS.md, On macOS)")
  #endif
}

/// Each test target with its count and its reads, refusing one with no reads here and reads whose target is gone.
func testTargets(_ counts: [String: Int]) throws -> [(String, Int, [String])] {
  let place = "testReads in Gate/Sources/TypedHTMLGate/TypedHTMLPart.swift"
  let gone = testReads.keys.filter { counts[$0] == nil }.sorted()
  guard gone.isEmpty else {
    throw Refused(
      "\(place) names \(gone.joined(separator: ", ")), which Package.swift has no more: delete it")
  }
  return try counts.sorted { $0.key < $1.key }.map { target, count in
    guard let reads = testReads[target] else {
      throw Refused("the test target \(target) has no reads: name in \(place) what its tests read")
    }
    return (target, count, reads)
  }
}
