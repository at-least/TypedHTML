/// Decision 68: a text that is equal to one of the same UTF-8 bytes alone, as HTML compares code points. Every value of
/// the library that is compared by its text is compared through this, and what `check()` keys by a text is keyed by it.
/// `String`'s own `==` and hash take two spellings of an accent as one, and bring a text to one form for it, in the
/// square of a run of combining marks.
package struct ByteText: Hashable, Sendable, ExpressibleByStringLiteral {
  package let text: String

  package init(_ text: String) {
    self.text = text
  }

  package init(stringLiteral text: String) {
    self.text = text
  }

  /// Its ASCII capitals lowered, for what HTML compares with ASCII case ignored.
  package var asciiLowercased: ByteText {
    ByteText(String(decoding: text.utf8.map(AttributeRules.asciiLowercased), as: UTF8.self))
  }

  package static func == (left: ByteText, right: ByteText) -> Bool {
    left.text.hasBytes(of: right.text)
  }

  package func hash(into hasher: inout Hasher) {
    hasher.combine(text.utf8.count)
    for byte in text.utf8 { hasher.combine(byte) }
  }
}
