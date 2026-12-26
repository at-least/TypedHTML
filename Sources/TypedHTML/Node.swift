public protocol Node: Sendable {
  func render(into writer: inout HTMLWriter)
}

public protocol Metadata: Node {}

public protocol Flow: Node {}

public protocol PhrasingOrHeading: Flow {}

public protocol Phrasing: PhrasingOrHeading {}

public protocol Heading: PhrasingOrHeading {}

extension Node {
  /// Decision 53: the page written as well as it can be, with what its nodes' inits refused, which a site logs.
  public func render() -> Rendered {
    var writer = HTMLWriter(root: self)
    writer.run()
    return Rendered(html: writer.html, refusals: writer.refusals)
  }
}

/// Decision 53. `refusals` are the inits' (and those of the parts left out at the cap), each at its line; `check()`
/// returns them with each element's path, and the page's own rules beside them.
public struct Rendered: Sendable {
  public let html: String
  public let refusals: [Refusal]
}

extension Optional: Node where Wrapped: Node {
  public func render(into writer: inout HTMLWriter) {
    if case .some(let node) = self {
      writer.child(node)
    }
  }
}

extension Optional: Metadata where Wrapped: Metadata {}
extension Optional: Flow where Wrapped: Flow {}
extension Optional: PhrasingOrHeading where Wrapped: PhrasingOrHeading {}
extension Optional: Phrasing where Wrapped: Phrasing {}

extension Array: Node where Element: Node {
  public func render(into writer: inout HTMLWriter) {
    for node in self {
      writer.child(node)
    }
  }
}

extension Array: Metadata where Element: Metadata {}
extension Array: Flow where Element: Flow {}
extension Array: PhrasingOrHeading where Element: PhrasingOrHeading {}
extension Array: Phrasing where Element: Phrasing {}
