internal import AttributeRules

/// Decision 12. It renders a tree as a loop over its own stack, so nesting depth costs heap, not the thread's stack
/// (decision 31).
public struct HTMLWriter: ~Copyable, Sendable {
  private var bytes: [UInt8] = []
  private var stack: [Step] = []
  private var deferredFrom = 0
  /// Where the content of the last `pre` or `textarea` starts, in `bytes`.
  private var newlineDroppedAt: Int?
  /// The elements whose start tag is in `bytes` and whose end tag is not: those around the node that is written next,
  /// as `PageWalker` counts them (decision 53). A tag that waits on `stack` counts once it is written.
  private var openElements = 0
  private var openParts = OpenParts()
  private var hasRefusedNesting = false
  private let root: any Node
  /// Decision 53: what the inits of the nodes it wrote refused, the first part past the cap, and each type of which
  /// a part within it was left out.
  private(set) var refusals: [Refusal] = []
  private var told: Set<Mistake> = []

  enum Step {
    case node(any Node)
    case markup(StaticString)
    case startTag(StaticString)
    case endTag(StaticString)
    case part([any Node], of: Any.Type)
    case partEnd
    case keepFirstNewline
    case text(String)
    case attributeValue(String)
    case raw(String)
  }

  init(root: any Node) {
    self.root = root
  }

  var html: String {
    String(decoding: bytes, as: UTF8.self)
  }

  fileprivate var isDeferring: Bool {
    stack.count > deferredFrom
  }

  mutating func run() {
    stack.append(.node(root))
    while let step = stack.popLast() {
      deferredFrom = stack.count
      switch step {
      case .node(let node):
        node.render(into: &self)
        stack.reverseSuffix(from: deferredFrom)
      case .markup(let value): markup(value)
      case .startTag(let name): startTag(name)
      case .endTag(let name): endTag(name)
      case .part(let content, let type):
        part(content, of: type)
        stack.reverseSuffix(from: deferredFrom)
      case .partEnd: openParts.leave()
      case .keepFirstNewline: keepFirstNewline()
      case .text(let value): text(value)
      case .attributeValue(let value): attributeValue(value)
      case .raw(let value): raw(value)
      }
    }
  }

  mutating func child(_ node: any Node) {
    stack.append(.node(node))
  }

  mutating func refuse(_ refused: [InitRefusal]) {
    for each in refused where told.insert(each.mistake).inserted {
      refusals.append(Refusal(each))
    }
  }

  /// Decision 53: a part that `OpenParts` does not enter writes nothing, which ends a part that contains itself.
  mutating func part(_ content: [any Node], of part: Any.Type) {
    guard !content.isEmpty else { return }
    // One that a site's own node renders after another node stands beside it, not in it.
    guard !isDeferring else { return stack.append(.part(content, of: part)) }
    switch openParts.enter(part, elements: openElements) {
    case .entered:
      for node in content {
        child(node)
      }
      stack.append(.partEnd)
    case .pastTheCap:
      // The page check names the path; one refusal for all that is past the cap.
      guard !hasRefusedNesting else { return }
      hasRefusedNesting = true
      refuse(
        part, nestedPastTheCap,
        fix:
          "check() names the path; build the deep levels as a list of siblings, and give a part that contains itself a case that holds none of it"
      )
    case .heldBack(let isFirst):
      if isFirst { refuse(part, heldBackWithinTheCap, fix: heldBackFix) }
    }
  }

  private mutating func refuse(_ part: Any.Type, _ rule: Wording, fix: String) {
    refusals.append(
      Refusal(
        fileID: String(describing: part), line: 0, path: "", pathWithoutIDs: "",
        text: RefusalText(rule), fix: fix))
  }

  /// Called right after the start tag of an element whose first newline the parser drops, so a text that begins with
  /// one keeps it (decision 12).
  mutating func keepFirstNewline() {
    guard !isDeferring else { return stack.append(.keepFirstNewline) }
    newlineDroppedAt = bytes.count
  }

  /// The one the parser drops, before a text written where it drops one. The parser reads a carriage return as a newline.
  private mutating func writeDroppedNewline(before value: String) {
    guard newlineDroppedAt == bytes.count, let first = value.utf8.first,
      first == UInt8(ascii: "\n") || first == UInt8(ascii: "\r")
    else { return }
    bytes.append(UInt8(ascii: "\n"))
  }

  mutating func text(_ value: String) {
    guard !isDeferring else { return stack.append(.text(value)) }
    writeDroppedNewline(before: value)
    for byte in value.utf8 {
      switch byte {
      case UInt8(ascii: "&"): bytes.append(contentsOf: "&amp;".utf8)
      case UInt8(ascii: "<"): bytes.append(contentsOf: "&lt;".utf8)
      case UInt8(ascii: ">"): bytes.append(contentsOf: "&gt;".utf8)
      default: bytes.append(byte)
      }
    }
  }

  /// The attribute mode of parsing.html's "Escaping a string": "<" and ">" too, as a noscript's content is raw text where
  /// scripting is on, which a "</noscript" in a quoted value ends (decision 12).
  mutating func attributeValue(_ value: String) {
    guard !isDeferring else { return stack.append(.attributeValue(value)) }
    for byte in value.utf8 {
      switch byte {
      case UInt8(ascii: "&"): bytes.append(contentsOf: "&amp;".utf8)
      case UInt8(ascii: "<"): bytes.append(contentsOf: "&lt;".utf8)
      case UInt8(ascii: ">"): bytes.append(contentsOf: "&gt;".utf8)
      case UInt8(ascii: "\""): bytes.append(contentsOf: "&quot;".utf8)
      default: bytes.append(byte)
      }
    }
  }

  mutating func markup(_ value: StaticString) {
    guard !isDeferring else { return stack.append(.markup(value)) }
    // A StaticString's bytes are the binary's, alive for the call.
    value.withUTF8Buffer { unsafe bytes.append(contentsOf: $0) }
  }

  /// Unescaped: `Raw`'s markup (decision 10), and a raw text element's source, whose init refused what would end
  /// the element or a noscript around it (29).
  mutating func raw(_ value: String) {
    guard !isDeferring else { return stack.append(.raw(value)) }
    writeDroppedNewline(before: value)
    bytes.append(contentsOf: value.utf8)
  }
}

extension HTMLWriter {
  /// Of an element that `endTag` ends. A void element, or one of SVG's that is written with no content, is open around
  /// nothing, and its start is `markup`.
  mutating func startTag(_ name: StaticString) {
    guard !isDeferring else { return stack.append(.startTag(name)) }
    openElements += 1
    markup("<")
    markup(name)
  }

  /// An element is written whole: it was built, so it ends. What is made as the render reaches it may have no end: a
  /// part's content, which `part` ends (decision 53), and what a node type of a site's own renders, which nothing here
  /// ends where it renders itself; `typedhtml-lint` refuses such a type (decision 40).
  mutating func endTag(_ name: StaticString) {
    guard !isDeferring else { return stack.append(.endTag(name)) }
    openElements -= 1
    markup("</")
    markup(name)
    markup(">")
  }
}

/// Shared by render and the page check, so the check judges the attributes a render writes (decision 33). One
/// method per kind of value, so no overload is resolved.
protocol AttributeWriter: ~Copyable {
  mutating func attribute(_ name: StaticString, _ value: String?)
  mutating func boolean(_ name: StaticString, _ value: Bool)
  mutating func reference(_ name: StaticString, _ value: ID?)
  mutating func references(_ name: StaticString, _ values: [ID])
  mutating func dataAttribute(_ name: StaticString, _ value: String)
  mutating func alt(_ value: Alt)
  /// Ids inside a value an `attribute` call already wrote (htmx's `#id`, SVG's `url(#id)`), for the page check alone.
  mutating func namedIDs(_ name: StaticString, _ ids: [ID])
}

extension HTMLWriter: AttributeWriter {
  mutating func attribute(_ name: StaticString, _ value: String?) {
    guard let value else { return }
    markup(" ")
    markup(name)
    markup("=\"")
    attributeValue(value)
    markup("\"")
  }

  mutating func boolean(_ name: StaticString, _ value: Bool) {
    guard value else { return }
    markup(" ")
    markup(name)
  }

  mutating func reference(_ name: StaticString, _ value: ID?) {
    attribute(name, value?.value)
  }

  mutating func references(_ name: StaticString, _ values: [ID]) {
    tokens(name, values.map(\.value))
  }

  mutating func dataAttribute(_ name: StaticString, _ value: String) {
    markup(" data-")
    markup(name)
    markup("=\"")
    attributeValue(value)
    markup("\"")
  }

  mutating func alt(_ value: Alt) {
    attribute("alt", value.value)
  }

  mutating func namedIDs(_ name: StaticString, _ ids: [ID]) {}
}

extension AttributeWriter where Self: ~Copyable {
  /// For an attribute whose absence means neither (`aria-expanded`, `translate`).
  mutating func keywordPair(_ name: StaticString, _ value: Bool?, on: String, off: String) {
    attribute(name, value.map { $0 ? on : off })
  }

  mutating func integer(_ name: StaticString, _ value: Int?) {
    attribute(name, value.map { String($0) })
  }

  mutating func keyword<Keyword: RawRepresentable<String>>(_ name: StaticString, _ value: Keyword?)
  {
    attribute(name, value?.rawValue)
  }

  mutating func keywords<Keyword: RawRepresentable<String>>(
    _ name: StaticString, _ values: [Keyword]
  ) {
    tokens(name, values.map(\.rawValue))
  }

  mutating func url(_ name: StaticString, _ value: URLValue?) {
    attribute(name, value?.value)
  }

  mutating func urls(_ name: StaticString, _ values: [URLValue]) {
    tokens(name, values.map(\.value))
  }

  mutating func classes(_ values: [Class]) {
    tokens("class", values.map(\.name))
  }

  mutating func tokens(_ name: StaticString, _ values: [String]) {
    guard !values.isEmpty else { return }
    attribute(name, values.joined(separator: " "))
  }
}

extension Array {
  /// A loop of swaps, as `self[start...].reverse()` measured slower in release.
  mutating func reverseSuffix(from start: Int) {
    var low = start
    var high = count - 1
    while low < high {
      swapAt(low, high)
      low += 1
      high -= 1
    }
  }
}

/// Decision 31.
let nestingLimit = 128

let nestedPastTheCap: Wording = "nested deeper than \(nestingLimit) elements and parts"

/// Decision 53: of a type of which `OpenParts` left a part out that is not too deep itself.
let heldBackWithinTheCap: Wording =
  "parts of this type no deeper than \(nestingLimit) elements and parts are left out too, as the type is repeated on a path nested deeper"

let heldBackFix =
  "mend that path as its own refusal says, and give the part that lays out the page and the one in each level of the data types of their own"
