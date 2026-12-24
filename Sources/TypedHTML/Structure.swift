public protocol TableCell: Node {}

public protocol SelectOption: Node {}

/// grouping-content.html: one or more terms, then one or more details (decision 21).
public struct DlGroup: Sendable {
  let terms: [Dt]
  let details: [Dd]

  public init(term: Dt, otherTerms: [Dt] = [], detail: Dd, otherDetails: [Dd] = []) {
    terms = [term] + otherTerms
    details = [detail] + otherDetails
  }

  func render(into writer: inout HTMLWriter) {
    for term in terms {
      writer.child(term)
    }
    for detail in details {
      writer.child(detail)
    }
  }

  func walk(_ walker: inout PageWalker) {
    walker.visit(terms)
    walker.visit(details)
  }
}

/// grouping-content.html: bare groups or "One or more div elements", one form for the whole list (decision 20).
public enum DlGroups: Sendable {
  case bare([DlGroup])
  case divs([DlDiv])

  func render(into writer: inout HTMLWriter) {
    switch self {
    case .bare(let groups):
      for group in groups {
        group.render(into: &writer)
      }
    case .divs(let divs):
      for div in divs {
        writer.child(div)
      }
    }
  }

  func walk(_ walker: inout PageWalker) {
    switch self {
    case .bare(let groups):
      for group in groups {
        group.walk(&walker)
      }
    case .divs(let divs): walker.visit(divs)
    }
  }
}

/// tables.html: "either zero or more tbody elements or one or more tr elements".
public enum TableRows: Sendable {
  case bodies([Tbody])
  case rows([Tr])

  func render(into writer: inout HTMLWriter) {
    switch self {
    case .bodies(let bodies):
      for body in bodies {
        writer.child(body)
      }
    case .rows(let rows):
      for row in rows {
        writer.child(row)
      }
    }
  }

  func walk(_ walker: inout PageWalker) {
    switch self {
    case .bodies(let bodies): walker.visit(bodies)
    case .rows(let rows): walker.visit(rows)
    }
  }
}

/// First or last: grouping-content.html allows no other place.
public enum FigureCaption: Sendable {
  case first(Figcaption)
  case last(Figcaption)

  func renderBefore(into writer: inout HTMLWriter) {
    if case .first(let caption) = self {
      writer.child(caption)
    }
  }

  func renderAfter(into writer: inout HTMLWriter) {
    if case .last(let caption) = self {
      writer.child(caption)
    }
  }

  func walkBefore(_ walker: inout PageWalker) {
    if case .first(let caption) = self {
      walker.visit(caption)
    }
  }

  func walkAfter(_ walker: inout PageWalker) {
    if case .last(let caption) = self {
      walker.visit(caption)
    }
  }
}

/// media.html: a media element with a `src` takes no `source`.
public enum MediaResource: Sendable {
  case src(URLValue)
  case sources([MediaSource])

  func check(
    _ element: StaticString, orLeaveOut part: StaticString, into found: inout InitRefusals
  ) {
    if case .src(let src) = self {
      src.checkFilled(element, "src", orLeaveOut: part, into: &found)
    }
  }

  func renderAttributes<Writer: AttributeWriter & ~Copyable>(into writer: inout Writer) {
    if case .src(let src) = self {
      writer.url("src", src)
    }
  }

  func render(into writer: inout HTMLWriter) {
    if case .sources(let sources) = self {
      for source in sources {
        writer.child(source)
      }
    }
  }

  func walk(_ walker: inout PageWalker) {
    if case .sources(let sources) = self {
      walker.visit(sources)
    }
  }
}

public struct RubyParentheses: Sendable {
  let open: Rp
  let close: Rp

  public init(open: Rp, close: Rp) {
    self.open = open
    self.close = close
  }

  func renderBefore(into writer: inout HTMLWriter) {
    writer.child(open)
  }

  func renderAfter(into writer: inout HTMLWriter) {
    writer.child(close)
  }

  func walkBefore(_ walker: inout PageWalker) {
    walker.visit(open)
  }

  func walkAfter(_ walker: inout PageWalker) {
    walker.visit(close)
  }
}

extension DlGroup: Nested {
  var levels: Int {
    max(nestedLevels(terms), nestedLevels(details))
  }
}

extension DlGroups: Nested {
  var levels: Int {
    switch self {
    case .bare(let groups): nestedLevels(groups)
    case .divs(let divs): nestedLevels(divs)
    }
  }
}

extension TableRows: Nested {
  var levels: Int {
    switch self {
    case .bodies(let bodies): nestedLevels(bodies)
    case .rows(let rows): nestedLevels(rows)
    }
  }
}

extension FigureCaption: Nested {
  var levels: Int {
    switch self {
    case .first(let caption), .last(let caption): caption.levels
    }
  }
}

extension MediaResource: Nested {
  var levels: Int {
    switch self {
    case .src: 0
    case .sources(let sources): nestedLevels(sources)
    }
  }
}

extension RubyParentheses: Nested {
  var levels: Int {
    max(open.levels, close.levels)
  }
}
