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

@Test func aFailedScriptsLinesAreReportedWithAMarkOrWithout() {
  let refused = #expect(throws: Refused.self) {
    try runScript(
      ["sh", "-c", "echo 'a.swift:2:1: error: y'; echo 'a.swift: no row'; exit 3"], fix: "add it")
  }
  #expect(
    refused.map(String.init(describing:))
      == "a.swift:2:1: error: y\na.swift: no row\nsh ended with exit status 3: add it")
}

@Test func aLongReportSaysHowManyLinesItLeavesOut() {
  let lines = scriptReport((1...203).map(String.init).joined(separator: "\n")).split(
    separator: "\n")
  #expect(lines.first == "(3 lines before these are left out)")
  #expect(lines.dropFirst().first == "4")
  #expect(lines.last == "203")
}
