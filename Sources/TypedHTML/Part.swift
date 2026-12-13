/// A list even for one element, so a part chooses its elements at run time (decision 9).
public protocol FlowPart: Flow {
  var content: [any Flow] { get }
}

extension FlowPart {
  public func render(into writer: inout HTMLWriter) {
    writer.part(content, of: Self.self)
  }
}

public protocol PhrasingPart: Phrasing {
  var content: [any Phrasing] { get }
}

extension PhrasingPart {
  public func render(into writer: inout HTMLWriter) {
    writer.part(content, of: Self.self)
  }
}

/// Decision 53: a kit's own rule refused (44), standing in its part's content where the refusal is about. It writes
/// nothing; `check()` returns it on the element it stands in, at `fileID` and `line` (the site's, which the part
/// passes on). `message` is "<what is wrong>: <the fix>", as each of TypedHTML's.
public struct KitRefusal: Phrasing {
  let refused: Refused

  public init(_ message: String, fileID: StaticString = #fileID, line: UInt = #line) {
    refused = Refused(site: CallSite(fileID: fileID, line: line), message: message)
  }

  public func render(into writer: inout HTMLWriter) {
    writer.refuse([refused])
  }
}

extension KitRefusal: WalkedNode {
  var levels: Int { 0 }

  func walk(_ walker: inout PageWalker) {
    walker.refuse(refused)
  }
}
