public import OneGate

/// The library and what it is built from.
private let library = ["Package.swift", "Sources/AttributeRules", "Sources/TypedHTML"]

/// What each test target reads: what it links, its own files, and the files of the repository its tests open.
let testReads: [String: [String]] = [
  // ReadmeTests compare README.md's example and refusal with the library's
  "AcceptanceTests": library + ["Tests/AcceptanceTests", "README.md"],
  // the generated files, in Sources, against what the generator writes from spec, and .gitattributes' marks on them
  "GenerateTests": [
    "Package.swift", "Sources", "Tests/GenerateTests", "spec", ".gitattributes",
  ],
  // the rules over the sources, the plugin, the acceptance tests and a fixture's page; README.md's lint lines;
  // spec/htmx's inherited attributes
  "SourceRulesTests": ["Package.swift", "Sources", "Plugins", "Tests", "README.md", "spec"],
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
      fix: "the lint plugin does not refuse what Tests/testdata plants, or refuses more")
  }
  // Linux's alone, as its libm is a library apart, which macOS's libSystem and the Static Linux SDK's libc hold
  // (decision 13). SwiftPM opens the folder of every target but the tests' of the package the
  // program depends on
  try steps.step(
    "link", on: .linux,
    reads: ["Package.swift", "Sources", "Plugins", "Tests/LinkFixture", "scripts/link.sh"]
  ) {
    let output = try passing(
      ["scripts/link.sh"],
      fix: "mend what the script's last line names: a program need import TypedHTML alone")
    for line in output.split(separator: "\n") where line.hasPrefix("link: ") {
      steps.say(String(line))
    }
  }
  // reads arm64 code by xcrun. The budgets are about twice what LargePageTests' largest parts' debug frames take; an
  // element's fields back in its struct, some 260 bytes a node, fail here (decision 31)
  try steps.step(
    "frame-sizes", on: .macOS,
    reads: library + ["Tests/AcceptanceTests", "scripts/frame-sizes.sh"]
  ) {
    let output = try passing(
      [
        "scripts/frame-sizes.sh", "--check", "productCard=6500", "largePart=4200",
        "totalsTable=2200",
      ],
      fix: "keep an element's fields in its one reference, and a part's content in its own function"
    )
    steps.say(output.split(separator: "\n").joined(separator: "; "))
  }
  // its texts are those of Xcode's compiler (decision 65)
  try steps.step(
    "compile-fail", on: .macOS,
    reads: library + [
      "Tests/CompileFail", "docs/compile-errors.md", "scripts/compile-fail.sh",
    ]
  ) {
    try passing(
      ["scripts/compile-fail.sh"],
      fix: "a refusal's text moved, or a row or a count of docs/compile-errors.md is wrong")
  }
  // what a site deploys; the tests above run on Linux as they are, under glibc (decision 34). SwiftPM opens the
  // executables' sources too, whichever product it builds
  try steps.step(
    "static-linux", on: .linux, reads: ["Package.swift", "Sources", "scripts/static-linux.sh"]
  ) {
    let output = try passing(
      ["scripts/static-linux.sh"],
      fix:
        "mend what the Static Linux SDK's compiler refuses in the library, or what the script says it lacks"
    )
    for line in output.split(separator: "\n") where line.hasPrefix("static-linux: ") {
      steps.say(String(line))
    }
  }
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
