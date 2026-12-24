internal import AttributeRules

// Decision 30. Path data and point lists are `String`: grammars of their own.

public protocol SVGContent: Node {}

/// `none` is `noPaint` (decision 26).
public enum Paint: Hashable, Sendable {
  case noPaint
  case currentColor
  case color(String)
  case url(ID)

  var text: String {
    switch self {
    case .noPaint: "none"
    case .currentColor: "currentColor"
    case .color(let color): color
    case .url(let id): "url(#\(cssIdentifier(id.value)))"
    }
  }

  public static func == (left: Paint, right: Paint) -> Bool {
    switch (left, right) {
    case (.noPaint, .noPaint), (.currentColor, .currentColor): true
    case (.color(let color), .color(let other)): ByteText(color) == ByteText(other)
    case (.url(let id), .url(let other)): id == other
    default: false
    }
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(text))
  }

  var ids: [ID] {
    if case .url(let id) = self { [id] } else { [] }
  }

  func check(into found: inout InitRefusals) {
    if case .url(let id) = self { id.check(into: &found) }
  }
}

public enum StrokeLinecap: String, Sendable {
  case butt
  case round
  case square
}

public enum StrokeLinejoin: String, Sendable {
  case miter
  case miterClip = "miter-clip"
  case round
  case bevel
  case arcs
}

public struct ViewBox: Hashable, Sendable {
  let minX: Double
  let minY: Double
  let width: Double
  let height: Double

  public init(minX: Double, minY: Double, width: Double, height: Double) {
    self.minX = minX
    self.minY = minY
    self.width = width
    self.height = height
  }

  var text: String {
    [minX, minY, width, height].map(svgNumber).joined(separator: " ")
  }

  func check(_ name: @autoclosure () -> Wording, into found: inout InitRefusals) {
    checkFinite(minX, "\(name()) minX", into: &found)
    checkFinite(minY, "\(name()) minY", into: &found)
    checkFinite(width, "\(name()) width", into: &found)
    checkFinite(height, "\(name()) height", into: &found)
  }
}

/// No `.px`: a plain number is one (decision 30).
public enum SVGLength: Hashable, Sendable {
  case number(Double)
  case em(Double)
  case percent(Double)

  var amount: Double {
    switch self {
    case .number(let amount), .em(let amount), .percent(let amount): amount
    }
  }

  var text: String {
    switch self {
    case .number(let amount): svgNumber(amount)
    case .em(let amount): svgNumber(amount) + "em"
    case .percent(let amount): svgNumber(amount) + "%"
    }
  }

  func check(_ name: @autoclosure () -> Wording, into found: inout InitRefusals) {
    checkFinite(amount, name(), into: &found)
  }
}

/// `noAlignment` is SVG's `none` (decision 26).
public enum PreserveAspectRatio: Hashable, Sendable {
  case noAlignment
  case align(SVGAlignment, SVGMeetOrSlice)

  var text: String {
    switch self {
    case .noAlignment: "none"
    case .align(let alignment, let meetOrSlice): "\(alignment.rawValue) \(meetOrSlice.rawValue)"
    }
  }
}

public enum SVGAlignment: String, Hashable, Sendable {
  case xMinYMin, xMidYMin, xMaxYMin
  case xMinYMid, xMidYMid, xMaxYMid
  case xMinYMax, xMidYMax, xMaxYMax
}

public enum SVGMeetOrSlice: String, Hashable, Sendable {
  case meet
  case slice
}

/// `name` is `<element> <parameter>` (decision 32).
func checkFinite(
  _ value: Double?, _ name: @autoclosure () -> Wording, into found: inout InitRefusals
) {
  if let value {
    found.require(value.isFinite, name(), .bare("\(value)"), ": give a finite number")
  }
}

/// Swift's shortest round-trip form is in SVG's number grammar. The element's init refuses a value not finite at its
/// caller's line (decision 53), and it is written as Swift spells it ("nan", "inf"), which a browser ignores.
func svgNumber(_ value: Double) -> String {
  if abs(value) < 1e15 {
    // not value.rounded() nor Int64(exactly:), which call libm's round and trunc, and a program on Linux that imports
    // neither Foundation nor Glibc links no libm (decision 13; scripts/link.sh)
    let whole = Int64(value)
    if Double(whole) == value {
      return String(whole)
    }
  }
  return value.description
}
