import Foundation
import SourceRules
import Testing

/// Decision 45: the generated files hold the text of each unavailable init, and only a fixture holds that the compiler
/// gives it as the first error of the mistake. So each text of a field given another kind of node, and of a required
/// parameter left out, is the first line of one.
@Test func eachRefusalOfAFieldOrARequiredParameterHasAFixture() throws {
  let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  let elements = try String(
    contentsOf: root.appending(path: "Sources/TypedHTML/Elements.generated.swift"), encoding: .utf8)
  let texts = elements.split(separator: "\n")
    .filter { $0.hasPrefix("  @available(*, unavailable, message: ") }
    .map { lex(String($0)).flatMap { $0.literalSegments() }.map(\.text).joined() }
    .filter { text in
      text.contains(/^\w+ (requires|takes) \w+:\s/)
        || text.contains(" takes Phrasing and Heading children: ")
    }
  #expect(texts.contains("Table takes caption: Caption(children: [...])"), "the texts are not read")
  let folder = root.appending(path: "Tests/CompileFail")
  let firstLines = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    .filter { $0.hasSuffix(".swift") }
    .map { try String(contentsOf: folder.appending(path: $0), encoding: .utf8) }
    .compactMap { $0.split(separator: "\n").first.map(String.init) }
  let held = firstLines.map { String($0.dropFirst("// error: ".count)) }
  for text in Set(texts).subtracting(held).sorted() {
    Issue.record(
      "no fixture draws this refusal: write Tests/CompileFail/<the mistake>.swift, a call that makes the mistake under the line \"// error: \(text)\""
    )
  }
}
