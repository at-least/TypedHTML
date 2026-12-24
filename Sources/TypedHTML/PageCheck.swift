internal import AttributeRules

public struct Refusal: Equatable, Sendable, CustomStringConvertible {
  public let fileID: String
  public let line: UInt
  /// Element names from the fragment's root, with `#id` or `:nth-of-type(n)` where a name alone would not say which.
  /// Decision 61: an id may be a page's data (`album-\(slug)`), so `description` writes the path with
  /// `:nth-of-type(n)` alone, and `withValue` writes this one.
  public let path: String
  /// An init's refusal (decision 53) is one rule, its fix in it, and `fix` is empty. Decision 61: it holds no value
  /// a page's data gave (`Words are empty or whitespace: …`, `ID: an id is one token, …`); `value` holds that.
  public let rule: String
  public let fix: String
  /// Decision 61: the value refused, exactly as given (a blank name, an id holding a space, `nan`), or nil when the
  /// refusal names none. Data may have given it (a person's name, email or phone), so a log leaves it out.
  public let value: String?
  /// The rule with the value written in its place.
  let ruleWithValue: String
  /// The path with no id in it.
  let pathWithoutIDs: String

  init(
    fileID: String, line: UInt, path: String, pathWithoutIDs: String, text: RefusalText,
    fix: String
  ) {
    self.fileID = fileID
    self.line = line
    self.path = path
    self.pathWithoutIDs = pathWithoutIDs
    rule = text.withoutValue
    self.fix = fix
    value = text.value?.value
    ruleWithValue = text.withValue
  }

  /// `fileID:line: path: rule: fix`, which holds no value a page's data gave (decision 61): what a server logs.
  public var description: String {
    text(pathWithoutIDs, rule)
  }

  /// Decision 61: `description` with the value quoted in its place in the rule (`Words "" are empty or
  /// whitespace: …`) and the ids in the path, for a test and `check()`'s output that a person reads; not for a log, as the value may be a
  /// person's name, email or phone.
  public var withValue: String {
    text(path, ruleWithValue)
  }

  private func text(_ path: String, _ rule: String) -> String {
    [fileID + ":\(line)", path, rule, fix].filter { !$0.isEmpty }.joined(separator: ": ")
  }
}

extension Node {
  /// Decision 33. Off a `Document`, a reference to an id is not judged: its target may stand outside the fragment.
  /// Decision 53: with the refusals of each element's init (and of the values it took), first for each element.
  public func check() -> [Refusal] {
    var walker = PageWalker()
    walker.run(self)
    let nesting = walker.nestingRefusal.map { [$0] } ?? []
    let loose = walker.looseRefused.map(Refusal.init)
    return nesting + loose + checkFragments(walker.finish(), isDocument: self is Document)
  }
}

protocol WalkedNode: Nested {
  func walk(_ walker: inout PageWalker)
}

/// Decision 53: the levels of elements a built value holds, which each element's init bounds (31), so freeing a tree,
/// which goes as deep as it does, fits a 128 KB thread. A part is 0: its content is made as the render reaches it.
protocol Nested {
  var levels: Int { get }
}

extension Optional: Nested where Wrapped: Node {}
extension Array: Nested where Element: Node {}

func nestedLevels(_ values: some Sequence) -> Int {
  values.reduce(0) { max($0, nestedLevels(of: $1)) }
}

func nestedLevels(of value: Any) -> Int {
  (value as? any Nested)?.levels ?? 0
}

/// `field`: the label of the one left out, as the call that made the element writes it.
func nestedTooDeep(leavingOut field: StaticString) -> Wording {
  "nested deeper than \(nestingLimit) elements: build the deep levels as a list of siblings; what \(field) holds is left out"
}

extension Optional: WalkedNode where Wrapped: Node {
  var levels: Int {
    map { nestedLevels(of: $0) } ?? 0
  }

  func walk(_ walker: inout PageWalker) {
    if case .some(let node) = self {
      walker.visit(node)
    }
  }
}

extension Array: WalkedNode where Element: Node {
  var levels: Int {
    nestedLevels(self)
  }

  func walk(_ walker: inout PageWalker) {
    for node in self {
      walker.visit(node)
    }
  }
}

extension String: WalkedNode {
  var levels: Int { 0 }

  func walk(_ walker: inout PageWalker) {
    walker.text(self)
  }
}

extension Words: WalkedNode {
  var levels: Int { 0 }

  func walk(_ walker: inout PageWalker) {
    walker.text(text)
  }
}

/// Noncopyable, so what it gathers has one owner (decision 35). It walks as `HTMLWriter` renders, over its own stack
/// (decision 31).
struct PageWalker: ~Copyable {
  private var roots: [CheckedElement] = []
  private var open:
    [(name: String, attributes: CheckedAttributes, site: CallSite, refused: [Refused])] = []
  private var openChildren: [[CheckedElement]] = []
  private var openContent: [(hasText: Bool, isOpaque: Bool)] = []
  private var openParts = OpenParts()
  private var stack: [Step] = []
  private var deferredFrom = 0
  /// The first level past the cap. The walk enters the parts the render writes, by one rule (`OpenParts`): a part that
  /// contains itself has no end. A built element past it ends, and is walked (decision 53).
  private(set) var nestingRefusal: Refusal?
  /// A kit's refusals that stand in no element.
  private(set) var looseRefused: [Refused] = []

  enum Step {
    case node(any Node)
    case enter(name: String, attributes: CheckedAttributes, site: CallSite, refused: [Refused])
    case exit
    case partEnd
    case text(String)
    case raw(RawMarkup, site: CallSite, refused: [Refused])
    case refuse(Refused)
  }

  private var isDeferring: Bool {
    stack.count > deferredFrom
  }

  mutating func run(_ root: any Node) {
    stack.append(.node(root))
    while let step = stack.popLast() {
      deferredFrom = stack.count
      switch step {
      case .node(let node):
        dispatch(node)
        stack.reverseSuffix(from: deferredFrom)
      case .enter(let name, let attributes, let site, let refused):
        enter(name, attributes, at: site, refused: refused)
      case .exit: exit()
      case .partEnd: openParts.leave()
      case .text(let value): text(value)
      case .raw(let markup, let site, let refused): raw(markup, at: site, refused: refused)
      case .refuse(let refused): refuse(refused)
      }
    }
  }

  /// A node of a site's own that is no part is opaque (decision 33); every node of the library's is a `WalkedNode`.
  private mutating func dispatch(_ node: any Node) {
    if let walked = node as? any WalkedNode {
      walked.walk(&self)
    } else if let part = node as? any FlowPart {
      enterPart(part, content: part.content)
    } else if let part = node as? any PhrasingPart {
      enterPart(part, content: part.content)
    } else if !openContent.isEmpty {
      openContent[openContent.count - 1].isOpaque = true
    }
  }

  mutating func visit(_ node: any Node) {
    stack.append(.node(node))
  }

  mutating func visitAll(_ nodes: [any Node]) {
    for node in nodes {
      visit(node)
    }
  }

  private mutating func enterPart(_ part: any Node, content: [any Node]) {
    guard !content.isEmpty else { return }
    let type = type(of: part)
    guard openParts.enter(type, elements: open.count) else { return checkNesting(at: type) }
    visitAll(content)
    stack.append(.partEnd)
  }

  /// Blank text alone is no text (decision 57): accname 1.2 trims a name, and Unicode whitespace or default-ignorable
  /// scalars draw nothing.
  mutating func text(_ value: String) {
    guard !isDeferring else { return stack.append(.text(value)) }
    guard !openContent.isEmpty, !AttributeRules.isBlank(value) else {
      return
    }
    openContent[openContent.count - 1].hasText = true
  }

  mutating func enter(
    _ name: StaticString, _ attributes: consuming ElementAttributes, at site: CallSite,
    refused: [Refused]
  ) {
    enter(name.description, attributes.finish(), at: site, refused: refused)
  }

  private mutating func enter(
    _ name: String, _ attributes: CheckedAttributes, at site: CallSite, refused: [Refused]
  ) {
    guard !isDeferring else {
      return stack.append(.enter(name: name, attributes: attributes, site: site, refused: refused))
    }
    open.append((name, attributes, site, refused))
    openChildren.append([])
    openContent.append((hasText: false, isOpaque: false))
    checkNesting()
  }

  /// `part`: the one just refused, which stands on no path.
  private mutating func checkNesting(at part: Any.Type? = nil) {
    let level = open.count + openParts.path.count + (part == nil ? 0 : 1)
    guard nestingRefusal == nil, level > nestingLimit else { return }
    let path = openParts.path + (part.map { [(type: $0, elements: open.count)] } ?? [])
    var levels: [String] = []
    var parts = path[...]
    for (index, element) in open.enumerated() {
      while let part = parts.first, part.elements == index {
        levels.append(String(describing: part.type))
        parts = parts.dropFirst()
      }
      levels.append("\(element.name) (\(element.site))")
    }
    levels += parts.map { String(describing: $0.type) }
    var repeated: [String] = []
    let partNames = path.map { String(describing: $0.type) }
    for name in partNames
    where !repeated.contains(name) && partNames.count(where: { $0 == name }) > 1 {
      repeated.append(name)
    }
    let fix =
      switch repeated.count {
      case 0: nestingFix
      case 1: "\(repeated[0]) contains itself; give its content a case that holds no \(repeated[0])"
      default:
        "\(repeated.joined(separator: " and ")) contain each other; give one's content a case that holds none of them"
      }
    let shown = (levels.prefix(3) + ["…"] + levels.suffix(4)).joined(separator: " > ")
    // A part records no line (it is a site's own type): with no element open, the refusal names the part.
    let site = open.last?.site
    nestingRefusal = Refusal(
      fileID: site?.fileID.description ?? partNames.last ?? "", line: site?.line ?? 0, path: shown,
      pathWithoutIDs: shown, text: RefusalText(nestedPastTheCap), fix: fix)
  }

  mutating func exit() {
    guard !isDeferring else { return stack.append(.exit) }
    let entered = open.removeLast()
    let content = openContent.removeLast()
    add(
      CheckedElement(
        name: entered.name, attributes: entered.attributes, site: entered.site,
        refused: entered.refused, children: openChildren.removeLast(),
        content: CheckedContent(hasText: content.hasText, isOpaque: content.isOpaque)))
  }

  /// Decision 53: a kit's refusal, kept on the element it stands in, or on the fragment where none is open.
  mutating func refuse(_ refused: Refused) {
    guard !isDeferring else { return stack.append(.refuse(refused)) }
    if open.isEmpty {
      looseRefused.append(refused)
    } else {
      open[open.count - 1].refused.append(refused)
    }
  }

  mutating func raw(_ markup: RawMarkup, at site: CallSite, refused: [Refused]) {
    guard !isDeferring else { return stack.append(.raw(markup, site: site, refused: refused)) }
    add(
      CheckedElement(
        name: CheckedElement.raw, attributes: CheckedAttributes(values: [:], references: []),
        site: site, refused: refused, children: [], raw: markup))
  }

  private mutating func add(_ element: CheckedElement) {
    if openChildren.isEmpty {
      roots.append(element)
    } else {
      openChildren[openChildren.count - 1].append(element)
    }
  }

  consuming func finish() -> [CheckedElement] {
    roots
  }
}

/// Freeing one frees its children within it, one nesting per level, which decision 31's cap bounds as it bounds the
/// node tree's.
final class CheckedElement {
  /// Capitalized, so no HTML element's name.
  static let raw = "Raw"

  let name: String
  let attributes: CheckedAttributes
  let site: CallSite
  /// Decision 53: what its init refused.
  let refused: [Refused]
  let children: [CheckedElement]
  let content: CheckedContent
  /// What a `Raw` writes, nil for an element.
  let raw: RawMarkup?

  init(
    name: String, attributes: CheckedAttributes, site: CallSite, refused: [Refused],
    children: [CheckedElement],
    content: CheckedContent = CheckedContent(hasText: false, isOpaque: false), raw: RawMarkup? = nil
  ) {
    self.name = name
    self.attributes = attributes
    self.site = site
    self.refused = refused
    self.children = children
    self.content = content
    self.raw = raw
  }

  var ids: [String] {
    (raw?.ids ?? []) + (self["id"].map { [$0] } ?? [])
  }

  subscript(attribute: String) -> String? {
    attributes.values[attribute]
  }

  func has(_ attribute: String) -> Bool {
    attributes.values[attribute] != nil
  }

  /// Not a template's contents: they are a fragment of their own.
  var descendants: [CheckedElement] {
    var found: [CheckedElement] = []
    var pending = Array(children.reversed())
    while let element = pending.popLast() {
      found.append(element)
      if element.name != "template" {
        pending += element.children.reversed()
      }
    }
    return found
  }
}

struct CheckedContent {
  let hasText: Bool
  let isOpaque: Bool
}

struct CheckedAttributes {
  let values: [String: String]
  let references: [(attribute: String, id: ID)]
}

struct ElementAttributes: AttributeWriter, ~Copyable {
  private var values: [String: String] = [:]
  private var references: [(attribute: String, id: ID)] = []

  mutating func attribute(_ name: StaticString, _ value: String?) {
    if let value { values[name.description] = value }
  }

  mutating func boolean(_ name: StaticString, _ value: Bool) {
    if value { values[name.description] = "" }
  }

  mutating func reference(_ name: StaticString, _ value: ID?) {
    attribute(name, value?.value)
    namedIDs(name, value.map { [$0] } ?? [])
  }

  mutating func references(_ name: StaticString, _ values: [ID]) {
    tokens(name, values.map(\.value))
    namedIDs(name, values)
  }

  mutating func dataAttribute(_ name: StaticString, _ value: String) {
    values["data-\(name)"] = value
  }

  mutating func namedIDs(_ name: StaticString, _ ids: [ID]) {
    references += ids.map { (attribute: name.description, id: $0) }
  }

  consuming func finish() -> CheckedAttributes {
    CheckedAttributes(values: values, references: references)
  }
}

private func checkFragments(_ roots: [CheckedElement], isDocument: Bool) -> [Refusal] {
  var refusals: [Refusal] = []
  var pending: [(roots: [CheckedElement], isTemplate: Bool)] = [(roots, false)]
  while let fragment = pending.popLast() {
    let checked = checkFragment(
      fragment.roots, isDocument: isDocument && !fragment.isTemplate,
      isTemplate: fragment.isTemplate)
    refusals += checked.refusals
    pending += checked.templates.reversed().map { ($0.children, true) }
  }
  return refusals
}

private struct Entry {
  let element: CheckedElement
  let depth: Int
  let siblings: [CheckedElement]
}

/// The labels of a fragment that name their control by its id, and where one may stand that the walk cannot read.
struct PageLabels {
  /// forms.html, the label element: its for "must be the ID of a labelable element", which it labels.
  private let byID: [String: [(label: CheckedElement, isRendered: Bool)]]
  /// The `for` of each label a `Raw` writes, which is taken to have words.
  let idsLabelledByRaw: Set<String>
  /// A `Raw` leaves a label open, so a typed control after it may stand in that label.
  let mayStandAround: Bool
  /// A node type of a site's own may write a label for any id.
  let mayNameAnyID: Bool

  fileprivate init(_ entries: [Entry]) {
    var byID: [String: [(label: CheckedElement, isRendered: Bool)]] = [:]
    var path: [CheckedElement] = []
    for entry in entries {
      path.removeLast(path.count - entry.depth)
      path.append(entry.element)
      if entry.element.name == "label", let id = entry.element["for"] {
        byID[id, default: []].append((entry.element, isRenderedAtLoad(path.reversed())))
      }
    }
    self.byID = byID
    let raws = entries.compactMap(\.element.raw)
    idsLabelledByRaw = Set(raws.flatMap(\.labelledIDs))
    mayStandAround = raws.contains(where: \.leavesALabelOpen)
    mayNameAnyID = entries.contains {
      $0.element.name != "template" && $0.element.content.isOpaque
    }
  }

  func ofID(_ id: String?) -> [(label: CheckedElement, isRendered: Bool)] {
    id.flatMap { byID[$0] } ?? []
  }
}

private func checkFragment(
  _ roots: [CheckedElement], isDocument: Bool, isTemplate: Bool
) -> (refusals: [Refusal], templates: [CheckedElement]) {
  var entries: [Entry] = []
  var pending = roots.reversed().map { Entry(element: $0, depth: 0, siblings: roots) }
  while let entry = pending.popLast() {
    entries.append(entry)
    let element = entry.element
    if element.name != "template" {
      let children = element.children
      pending += children.reversed().map {
        Entry(element: $0, depth: entry.depth + 1, siblings: children)
      }
    }
  }
  let idCounts = Dictionary(
    entries.flatMap(\.element.ids).map { ($0, 1) }, uniquingKeysWith: +)
  var page = PageState(labels: PageLabels(entries), judgesNames: !isTemplate)
  let ids = Set(idCounts.keys)
  var refusals: [Refusal] = []
  var referenceRefusals: [Refusal] = []
  var templates: [CheckedElement] = []
  var ancestors: [CheckedElement] = []
  var ruledAncestors: [CheckedElement] = []
  var ruledDepths: [Int] = []
  var segments: [PathSegment] = []
  for entry in entries {
    ancestors.removeLast(ancestors.count - entry.depth)
    while let depth = ruledDepths.last, depth >= entry.depth {
      ruledDepths.removeLast()
      ruledAncestors.removeLast()
    }
    segments.removeLast(segments.count - entry.depth)
    segments.append(
      isDocument && entry.depth == 0
        ? PathSegment(withID: "html", withoutID: "html")
        : pathSegment(entry.element, siblings: entry.siblings, idCounts: idCounts))
    do {
      // A document's path starts at head or body: every path would start with html.
      let visit = Visit(
        element: entry.element, ancestors: ancestors, ruledAncestors: ruledAncestors,
        segments: isDocument && entry.depth > 0 ? segments.dropFirst() : segments[...])
      refusals += entry.element.refused.map { Refusal(visit, $0) }
      refusals += pageRules(visit, page: &page, isDocument: isDocument).map { Refusal(visit, $0) }
      if isDocument {
        referenceRefusals += referenceRule(visit, ids: ids).map { Refusal(visit, $0) }
      }
    }
    ancestors.append(entry.element)
    if ruledAncestorNames.contains(entry.element.name) {
      ruledAncestors.append(entry.element)
      ruledDepths.append(entry.depth)
    }
    if entry.element.name == "template" {
      templates.append(entry.element)
    }
  }
  return (refusals + referenceRefusals, templates)
}

extension Refusal {
  init(_ visit: Visit, _ broken: Broken) {
    self.init(
      fileID: visit.element.site.fileID.description, line: visit.element.site.line,
      path: visit.path, pathWithoutIDs: visit.pathWithoutIDs, text: broken.text,
      fix: broken.fix.text)
  }

  /// At the line of the value's init or of the kit that named it (48), which may not be the element's.
  init(_ visit: Visit, _ refused: Refused) {
    self.init(refused, path: visit.path, pathWithoutIDs: visit.pathWithoutIDs)
  }

  /// A kit's refusal standing in no element: its path is empty.
  init(_ refused: Refused) {
    self.init(refused, path: "", pathWithoutIDs: "")
  }

  private init(_ refused: Refused, path: String, pathWithoutIDs: String) {
    self.init(
      fileID: refused.site.fileID.description, line: refused.site.line, path: path,
      pathWithoutIDs: pathWithoutIDs, text: refused.text, fix: "")
  }
}

/// Its ancestors and path share the walk's stacks, so a visit costs nothing per level above it.
struct Visit {
  let element: CheckedElement
  let ancestors: [CheckedElement]
  /// Those named in `ruledAncestorNames`, nearest last.
  let ruledAncestors: [CheckedElement]
  let segments: ArraySlice<PathSegment>

  var ancestorsNearestFirst: ReversedCollection<[CheckedElement]> {
    ancestors.reversed()
  }

  var path: String {
    segments.map(\.withID).joined(separator: " > ")
  }

  var pathWithoutIDs: String {
    segments.map(\.withoutID).joined(separator: " > ")
  }
}

/// Names are not judged in a template's contents, which a script fills before they are shown. Noncopyable, so what
/// it counts has one owner (decision 35).
struct PageState: ~Copyable {
  let labels: PageLabels
  let judgesNames: Bool
  var ids: Set<String> = []
  var visibleMains = 0
  var bases = 0
}

/// Decision 61: `withoutID` names the element by its place alone, as its id may be a page's data.
struct PathSegment {
  let withID: String
  let withoutID: String
}

private func pathSegment(
  _ element: CheckedElement, siblings: [CheckedElement], idCounts: [String: Int]
) -> PathSegment {
  let same = siblings.filter { $0.name == element.name }
  let placed =
    same.count > 1
    ? same.firstIndex(where: { $0 === element }).map { index in
      element.name + ":nth-of-type(\(index + 1))"
    } : nil
  let withoutID = placed ?? element.name
  guard let id = element["id"], idCounts[id] == 1 else {
    return PathSegment(withID: withoutID, withoutID: withoutID)
  }
  return PathSegment(withID: element.name + "#" + id, withoutID: withoutID)
}

let nestingFix = "a page nests tens of elements: build the deep levels as a list of siblings"
