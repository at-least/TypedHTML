import OneGate
import Testing

@testable import TypedHTMLGate

private let counts = ["AcceptanceTests": 3, "GenerateTests": 2, "SourceRulesTests": 1]

@Test func eachTestTargetComesWithItsCountAndReads() throws {
  let targets = try testTargets(counts)
  #expect(targets.map(\.0) == ["AcceptanceTests", "GenerateTests", "SourceRulesTests"])
  #expect(targets.map(\.1) == [3, 2, 1])
  #expect(targets.map(\.2) == targets.map { testReads[$0.0] })
}

@Test func aTestTargetWithNoReadsIsRefused() {
  let refused = #expect(throws: Refused.self) {
    try testTargets(counts.merging(["KitTests": 1]) { $1 })
  }
  #expect(refused.map(String.init(describing:))?.contains("KitTests has no reads") == true)
}

@Test func readsOfATestTargetThatIsGoneAreRefused() {
  var fewer = counts
  fewer["GenerateTests"] = nil
  let refused = #expect(throws: Refused.self) { try testTargets(fewer) }
  #expect(refused.map(String.init(describing:))?.contains("GenerateTests, which") == true)
}

/// Each a failed script's output, whose every line but the build's is wanted.
@Test(arguments: [
  [
    "Tests/CompileFail/a.swift:2:1: error: y",
    "Tests/CompileFail/b.swift: no row in docs/compile-errors.md",
    "Tests/CompileFail/B_b.swift: name it in lowercase letters, digits and -",
    "docs/compile-errors.md: its counts are not its table's; write: 3",
  ],
  ["a.swift:2: error: y", "plugin: Measured.swift was refused, where excluded"],
  ["a.swift:2: error: y", "frame-sizes: no function largePart() in AcceptanceTests"],
])
func aFailedScriptsOwnLinesAreReported(lines: [String]) {
  #expect(
    why((["[1/2] Compiling"] + lines).joined(separator: "\n"), marks: scriptMarks)
      == lines.joined(separator: "\n"))
}

@Test func whatDockerSaysWhenItDoesNotRunIsReported() {
  let output = """
    docker: Cannot connect to the Docker daemon
    linux: swift test, typedhtml-lint or the plugin failed in swift:6.4.2
    """
  #expect(why(output, marks: scriptMarks) == output)
}
