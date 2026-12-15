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
