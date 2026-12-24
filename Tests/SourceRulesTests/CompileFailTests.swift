import Foundation
import SourceRules
import Testing

/// Decision 45: the generated files hold the text of each unavailable init, and only a fixture holds that the compiler
/// gives it as the first error of the mistake. So each text of a field given another kind of node, and of a required
/// parameter left out, and of a `src:` that is given as `resource:`, is the first line of one. Not each of an element
/// of phrasing children given flow ("Em takes Phrasing children: …"): `P` and `A` stand for them all. The generator
/// writes them in one sentence, on one overload (`children: [any Flow]`) of the same init, so the compiler comes to
/// each as to `P`'s, and only the fix differs: Span, or the element's twin that takes flow, as `A`'s ABlock. `Span`'s
/// own, which cannot be Span, has one.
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
        || text.contains(" takes its source as ")
        || text.hasPrefix("Span takes Phrasing children: ")
    }
  // One of each kind the filter lets pass: a kind reworded would else be read as one that has no text.
  for known in [
    "Table takes caption: Caption(children: [...])",
    "Details requires summary: Summary(children: [...]), the line that opens it",
    "Summary takes Phrasing and Heading children: put a Flow element beside the Summary, or use Span",
    #"Audio takes its source as resource: write Audio(resource: .src("…"))"#,
    "Span takes Phrasing children: put a Flow element beside the Span, or, where Flow may stand, write a Div in place of the Span",
  ] {
    #expect(
      texts.contains(known),
      "Elements.generated.swift has no refusal \"\(known)\": where its kind is worded otherwise now, write the new words here and in the filter above"
    )
  }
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

/// Decision 5: whoever is told to use the element they wrote has no fix.
@Test func noRefusalOfAnElementNamesTheElementItselfAsTheFix() throws {
  let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  for file in ["Elements.generated.swift", "SVG.generated.swift", "ARIA.generated.swift"] {
    let source = try String(
      contentsOf: root.appending(path: "Sources/TypedHTML/" + file), encoding: .utf8)
    for line in source.split(separator: "\n") where line.contains("message: ") {
      let text = lex(String(line)).flatMap { $0.literalSegments() }.map(\.text).joined()
      #expect(
        !text.contains(/^(\w+) .*\b(or use|use|put it in) \1\b/),
        "\(file): \"\(text)\" names what was written as its fix: name another in Sources/generate")
    }
  }
}
