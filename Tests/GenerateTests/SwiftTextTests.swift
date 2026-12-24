import Testing

@testable import generate

/// The compiler reads the generated source by scalar: a quote ends a literal, and a backslash begins an escape, whatever
/// combining mark follows it. `==` takes two spellings of one text for equal, so the scalars are compared.
@Test func aMarkWithACombiningOneAfterItIsEscapedAndTakenOut() {
  let literal = swiftLiteral("a\\\u{301}b\"\u{301}c\\\"")
  #expect(
    Array(literal.unicodeScalars) == Array("\"a\\\\\u{301}b\\\"\u{301}c\\\\\\\"\"".unicodeScalars))
  #expect(swiftLiteral("") == "\"\"")
  #expect(Array(withoutBackticks("`a`\u{301}").unicodeScalars) == ["a", "\u{301}"])
  #expect(withoutBackticks("`class`") == "class")
  #expect(withoutBackticks("title") == "title")
}
