/// Decision 41.
extension String: Phrasing {
  public func render(into writer: inout HTMLWriter) {
    writer.text(self)
  }
}

/// A list standing as one child (decision 8), which a cast from `any Phrasing` finds in an optional too.
private protocol ListedChildren {
  func checkWords(into found: inout InitRefusals)
}

extension Array: ListedChildren where Element: Node {
  fileprivate func checkWords(into found: inout InitRefusals) {
    TypedHTML.checkWords(self, into: &found)
  }
}

/// A `String` child may be empty: only `Words` names something (decision 42).
func checkWords<Children: Sequence>(_ children: Children, into found: inout InitRefusals) {
  for child in children {
    if let words = child as? Words {
      words.check(into: &found)
    } else if let list = child as? any ListedChildren {
      list.checkWords(into: &found)
    }
  }
}

/// Phrasing, so the compiler reports it unavailable before trying a conversion (decision 41).
@available(*, unavailable, message: "a String is text: write \"x\" where Text(\"x\") stood")
public struct Text: Phrasing {
  public init(_ value: String) {}

  public func render(into writer: inout HTMLWriter) {}
}

/// Phrasing, so the compiler names the fix where it would say only that the value is not `any Phrasing` (decision 45).
@available(
  *, unavailable, message: "a number is no text: write \"\\(number)\", or the words it counts"
)
extension Int: Phrasing {
  public func render(into writer: inout HTMLWriter) {}
}

@available(
  *, unavailable,
  message: "a number is no text: write \"\\(number)\", formatted as the page shows it"
)
extension Double: Phrasing {
  public func render(into writer: inout HTMLWriter) {}
}

@available(*, unavailable, message: "a Substring is no text: write String(substring)")
extension Substring: Phrasing {
  public func render(into writer: inout HTMLWriter) {}
}
