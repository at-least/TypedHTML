internal import AttributeRules

/// `reason` is not kept: it explains each use where it stands, so it is refused empty, as `Words` are (decision 10).
@_spi(Raw)
public struct Raw: Phrasing, WalkedNode {
  let html: String
  let site: CallSite
  /// Decision 53.
  let refused: [InitRefusal]

  public init(reason: Words, html: String, fileID: StaticString = #fileID, line: UInt = #line) {
    let site = CallSite(fileID: fileID, line: line)
    var found = InitRefusals(site)
    reason.check(into: &found)
    self.html = html
    self.site = site
    refused = found.list
  }

  /// Decision 45.
  @available(
    *, unavailable,
    message:
      "reason takes Words, not a String: pass along the Words the text was made as, or write Words(text) ?? \"what shows when it is blank\"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text"
  )
  public init(reason: String, html: String, fileID: StaticString = #fileID, line: UInt = #line) {
    fatalError("unavailable")
  }

  public func render(into writer: inout HTMLWriter) {
    writer.refuse(refused)
    writer.raw(html)
  }

  var levels: Int { 1 }

  func walk(_ walker: inout PageWalker) {
    walker.raw(rawMarkup(html), at: site, refused: refused)
  }
}

enum RawTextElement {
  case script
  case style
}

/// scripting.html's "Restrictions for contents of script elements" (decision 29). Decision 53: a source refused is
/// stored empty, as it would end the element, or a noscript around it, and write what follows as markup.
func checkedRawText(_ text: String, element: RawTextElement, into found: inout InitRefusals)
  -> String
{
  let refusals = rawTextRefusals(text, element: element)
  for refusal in refusals {
    found.refuse(refusal)
  }
  return refusals.isEmpty ? text : ""
}

/// What would end the element, or a noscript around it, whose content is raw text where scripting is on (parsing.html,
/// "in body"), and write what follows as markup. The init does not know where the element will stand, so it refuses
/// "</noscript" everywhere.
/// Decision 61: a refusal names what the source holds by the library's own text, never the source.
func rawTextRefusals(_ text: String, element: RawTextElement) -> [Wording] {
  func held(_ sought: [StaticString]) -> [StaticString] {
    sought.filter { text.containsIgnoringASCIICase($0.description) }
  }
  switch element {
  case .script:
    let fix: StaticString = "write its \"<\" as \\x3C in a string (\\u003C in JSON)"
    return held(["<!--", "<script", "</script"]).map {
      "InlineScript source holds \"\($0)\", which ends or changes the script element: \(fix)"
    }
      + held(["</noscript"]).map {
        "InlineScript source holds \"\($0)\", which ends a noscript around the script element: \(fix)"
      }
  case .style:
    let fix: StaticString = "write its \"<\" as \\3C in CSS"
    return held(["</style"]).map {
      "Style source holds \"\($0)\", which ends the element: \(fix)"
    }
      + held(["</noscript"]).map {
        "Style source holds \"\($0)\", which ends a noscript around the style element: \(fix)"
      }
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
