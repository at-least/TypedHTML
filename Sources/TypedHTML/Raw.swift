internal import AttributeRules

/// `reason` is never read: it explains each use where it stands, so it traps empty, as `Words` do (decision 10).
@_spi(Raw)
public struct Raw: Phrasing, WalkedNode {
  let reason: Words
  let html: String
  let site: CallSite

  public init(reason: Words, html: String, fileID: StaticString = #fileID, line: UInt = #line) {
    let site = CallSite(fileID: fileID, line: line)
    reason.check(at: site)
    self.reason = reason
    self.html = html
    self.site = site
  }

  /// Decision 45.
  @available(
    *, unavailable,
    message:
      "reason takes Words, not a String: pass along the Words the text was made as, or write Words(text) ?? \"what shows when it is blank\""
  )
  public init(reason: String, html: String, fileID: StaticString = #fileID, line: UInt = #line) {
    fatalError("unavailable")
  }

  public func render(into writer: inout HTMLWriter) {
    writer.raw(html)
  }

  func walk(_ walker: inout PageWalker) {
    walker.raw(ids: markupIDs(html), at: site)
  }
}

enum RawTextElement {
  case script
  case style
}

/// scripting.html's "Restrictions for contents of script elements" (decision 29).
func checkRawText(_ text: String, element: RawTextElement, at site: CallSite) {
  switch element {
  case .script:
    for sequence in ["<!--", "<script", "</script"] {
      site.require(
        !text.containsIgnoringASCIICase(sequence),
        "InlineScript source holds \"\(sequence)\", which ends or changes the script element: write its \"<\" as \\x3C in a string (\\u003C in JSON)"
      )
    }
  case .style:
    site.require(
      !text.containsIgnoringASCIICase("</style"),
      "Style source holds \"</style\", which ends the element: write its \"<\" as \\3C in CSS")
  }
}

extension String {
  fileprivate func containsIgnoringASCIICase(_ sought: String) -> Bool {
    let bytes = Array(utf8)
    let needle = sought.utf8.map(asciiLowercased)
    guard bytes.count >= needle.count else { return false }
    return (0...(bytes.count - needle.count)).contains { start in
      needle.indices.allSatisfy { offset in
        let byte = bytes[start + offset]
        return asciiLowercased(byte) == needle[offset]
      }
    }
  }
}
