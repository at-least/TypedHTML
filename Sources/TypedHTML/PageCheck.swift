internal import AttributeRules

public struct Refusal: Equatable, Sendable, CustomStringConvertible {
  public let fileID: String
  public let line: UInt
  /// Element names from the fragment's root, with `#id` or `:nth-of-type(n)` where a name alone would not say which.
  /// Of a mistake in a value that several elements take, or in one made of it, which is told once (decision 53), it names
  /// the first of them in the page; a template's contents come after the rest of the page.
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

  public static func == (left: Refusal, right: Refusal) -> Bool {
    left.line == right.line && left.texts == right.texts
  }

  /// Every text it holds: `ruleWithValue` tells how the value stands in the rule, which has it apart.
  private var texts: [ByteText?] {
    [fileID, path, pathWithoutIDs, rule, ruleWithValue, fix, value].map { text in
      text.map { ByteText($0) }
    }
  }

  /// `fileID:line: path: rule: fix`, which holds no value a page's data gave (decision 61): what a server logs.
  /// - Complexity: O(n) in the bytes of the text it gives, which it joins at each read.
  public var description: String {
    text(pathWithoutIDs, rule)
  }

  /// Decision 61: `description` with the value quoted in its place in the rule (`Words "" are empty or
  /// whitespace: …`) and the ids in the path, for a test and `check()`'s output that a person reads; not for a log, as the value may be a
  /// person's name, email or phone.
  /// - Complexity: O(n) in the bytes of the text it gives, which it joins at each read.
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
    let nesting = walker.nestingRefusals
    let looseRefused = walker.looseRefused
    var told: Set<Mistake> = []
    let ofElements = checkFragments(walker.finish(), isDocument: self is Document, told: &told)
    // Judged last, so that what an element tells too has the element's path.
    let loose = looseRefused.filter { told.insert($0.mistake).inserted }.map(Refusal.init)
    return nesting + loose + ofElements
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
    walker.words(self)
  }
}

/// Noncopyable, so what it gathers has one owner (decision 35). It walks as `HTMLWriter` renders, over its own stack
/// (decision 31).
struct PageWalker: ~Copyable {
  private var roots: [CheckedElement] = []
  private var open:
    [(name: String, attributes: CheckedAttributes, site: CallSite, refused: [InitRefusal])] = []
  private var openChildren: [[CheckedElement]] = []
  private var openContent: [(hasText: Bool, isOpaque: Bool, isNameRefused: Bool)] = []
  private var openParts = OpenParts()
  private var stack: [Step] = []
  private var deferredFrom = 0
  /// The first level past the cap, then each type of which a part within it was left out. The walk enters the parts the
  /// render writes, by one rule (`OpenParts`): a part that contains itself has no end. A built element past the cap ends,
  /// and is walked (decision 53).
  private(set) var nestingRefusals: [Refusal] = []
  /// A kit's refusals that stand in no element.
  private(set) var looseRefused: [InitRefusal] = []

  enum Step {
    case node(any Node)
    case enter(name: String, attributes: CheckedAttributes, site: CallSite, refused: [InitRefusal])
    case exit
    case partEnd
    case text(String)
    case words(Words)
    case raw(RawMarkup, site: CallSite, refused: [InitRefusal])
    case refuse(InitRefusal)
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
      case .words(let value): words(value)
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
    switch openParts.enter(type, elements: open.count) {
    case .entered:
      visitAll(content)
      stack.append(.partEnd)
    case .pastTheCap: checkNesting(at: type)
    case .heldBack(let isFirst):
      // A type is held back by a part past the cap alone, whose refusal is there already.
      if isFirst { refuseNesting(at: type, heldBackWithinTheCap, fix: heldBackFix) }
    }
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

  /// Blank ones were refused by the init of the element that holds them, and are then a name given and refused (decision
  /// 42). Those that a part's content holds outside any element of its own no init took (`openParts` has that part at
  /// this depth), so nothing but the missing name tells of them.
  mutating func words(_ value: Words) {
    guard !isDeferring else { return stack.append(.words(value)) }
    text(value.text)
    if value.isBlank, !openContent.isEmpty, openParts.path.last?.elements != open.count {
      openContent[openContent.count - 1].isNameRefused = true
    }
  }

  mutating func enter(
    _ name: StaticString, _ attributes: consuming ElementAttributes, at site: CallSite,
    refused: [InitRefusal]
  ) {
    enter(name.description, attributes.finish(), at: site, refused: refused)
  }

  private mutating func enter(
    _ name: String, _ attributes: CheckedAttributes, at site: CallSite, refused: [InitRefusal]
  ) {
    guard !isDeferring else {
      return stack.append(.enter(name: name, attributes: attributes, site: site, refused: refused))
    }
    open.append((name, attributes, site, refused))
    openChildren.append([])
    openContent.append((hasText: false, isOpaque: false, isNameRefused: false))
    checkNesting()
  }

  /// `part`: the one just refused, which stands on no path.
  private mutating func checkNesting(at part: Any.Type? = nil) {
    let level = open.count + openParts.path.count + (part == nil ? 0 : 1)
    guard nestingRefusals.isEmpty, level > nestingLimit else { return }
    var repeated: [String] = []
    let partNames = (openParts.path.map(\.type) + (part.map { [$0] } ?? [])).map {
      String(describing: $0)
    }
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
    refuseNesting(at: part, nestedPastTheCap, fix: fix)
  }

  /// `part`: the one not entered, which stands on no path, or `nil` for the innermost open element.
  private mutating func refuseNesting(at part: Any.Type?, _ rule: Wording, fix: String) {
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
    let (first, last) = (3, 4)
    let shown =
      levels.count > first + last ? levels.prefix(first) + ["…"] + levels.suffix(last) : levels[...]
    let shownPath = shown.joined(separator: " > ")
    // A part records no line (it is a site's own type): with no element open, the refusal names the part.
    let site = open.last?.site
    nestingRefusals.append(
      Refusal(
        fileID: site?.fileID.description ?? path.last.map { String(describing: $0.type) } ?? "",
        line: site?.line ?? 0, path: shownPath, pathWithoutIDs: shownPath, text: RefusalText(rule),
        fix: fix))
  }

  mutating func exit() {
    guard !isDeferring else { return stack.append(.exit) }
    let entered = open.removeLast()
    let content = openContent.removeLast()
    add(
      CheckedElement(
        name: entered.name, attributes: entered.attributes, site: entered.site,
        refused: entered.refused, children: openChildren.removeLast(),
        content: CheckedContent(
          hasText: content.hasText, isOpaque: content.isOpaque,
          isNameRefused: content.isNameRefused)))
  }

  /// Decision 53: a kit's refusal, kept on the element it stands in, or on the fragment where none is open. Where a name
  /// is read from that element's content, it is taken to be about the name (42).
  mutating func refuse(_ refused: InitRefusal) {
    guard !isDeferring else { return stack.append(.refuse(refused)) }
    if open.isEmpty {
      looseRefused.append(refused)
    } else {
      open[open.count - 1].refused.append(refused)
      openContent[openContent.count - 1].isNameRefused = true
    }
  }

  mutating func raw(_ markup: RawMarkup, at site: CallSite, refused: [InitRefusal]) {
    guard !isDeferring else { return stack.append(.raw(markup, site: site, refused: refused)) }
    add(
      CheckedElement(
        name: CheckedElement.raw,
        attributes: CheckedAttributes(values: [:], references: [], isAltRefused: false),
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
  let refused: [InitRefusal]
  let children: [CheckedElement]
  let content: CheckedContent
  /// What a `Raw` writes, nil for an element.
  let raw: RawMarkup?

  init(
    name: String, attributes: CheckedAttributes, site: CallSite, refused: [InitRefusal],
    children: [CheckedElement],
    content: CheckedContent = CheckedContent(
      hasText: false, isOpaque: false, isNameRefused: false), raw: RawMarkup? = nil
  ) {
    self.name = name
    self.attributes = attributes
    self.site = site
    self.refused = refused
    self.children = children
    self.content = content
    self.raw = raw
  }

  var ids: [ByteText] {
    (raw?.ids ?? []) + (self["id"].map { [$0] } ?? [])
  }

  subscript(attribute: String) -> ByteText? {
    attributes.values[attribute].map { ByteText($0) }
  }

  func has(_ attribute: String) -> Bool {
    attributes.values[attribute] != nil
  }
}

struct CheckedContent {
  let hasText: Bool
  let isOpaque: Bool
  /// Blank `Words` that an init refused, or a `KitRefusal`, stand in it.
  let isNameRefused: Bool

  /// Whether a name read from it is not missing: one there, one that the walk cannot read (decision 36), or one that was
  /// refused already, which its own refusal tells (42).
  var givesName: Bool { hasText || isOpaque || isNameRefused }
}

struct CheckedAttributes {
  let values: [String: String]
  let references: [(attribute: String, id: ID)]
  /// An `alt` of blank `Words`, refused, whose text may be that of `.decorative`.
  let isAltRefused: Bool
}

struct ElementAttributes: AttributeWriter, ~Copyable {
  private var values: [String: String] = [:]
  private var references: [(attribute: String, id: ID)] = []
  private var isAltRefused = false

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

  mutating func alt(_ value: Alt) {
    attribute("alt", value.value)
    if case .text(let words) = value, words.isBlank { isAltRefused = true }
  }

  mutating func namedIDs(_ name: StaticString, _ ids: [ID]) {
    references += ids.map { (attribute: name.description, id: $0) }
  }

  consuming func finish() -> CheckedAttributes {
    CheckedAttributes(values: values, references: references, isAltRefused: isAltRefused)
  }
}

/// `told`: what has been refused, of which each is told once (decision 53).
private func checkFragments(
  _ roots: [CheckedElement], isDocument: Bool, told: inout Set<Mistake>
) -> [Refusal] {
  var refusals: [Refusal] = []
  var swaps = ReplySwaps()
  // The fragment, then its templates in their order, which is htmx's in a reply; no swap reads a document's templates.
  var pending: [(roots: [CheckedElement], isTemplate: Bool, isSwapped: Bool)] = [
    (roots, false, !isDocument)
  ]
  while let fragment = pending.popLast() {
    let checked = checkFragment(
      fragment.roots, isDocument: isDocument && !fragment.isTemplate,
      isTemplate: fragment.isTemplate, isSwapped: fragment.isSwapped, swaps: &swaps,
      told: &told)
    refusals += checked.refusals
    pending += checked.templates.reversed().map {
      ($0.element.children, true, $0.isSwapped)
    }
  }
  return refusals
}

struct Entry {
  let element: CheckedElement
  let depth: Int
  /// Its number among its siblings of the same name, from 1, or nil where it is the one.
  let place: Int?
}

/// Each name is counted once for all the siblings, so a long list takes a step for each.
private func entries(_ siblings: [CheckedElement], depth: Int) -> [Entry] {
  let counts = Dictionary(siblings.map { ($0.name, 1) }, uniquingKeysWith: +)
  var places: [String: Int] = [:]
  return siblings.map { element in
    guard let count = counts[element.name], count > 1 else {
      return Entry(element: element, depth: depth, place: nil)
    }
    let place = places[element.name, default: 0] + 1
    places[element.name] = place
    return Entry(element: element, depth: depth, place: place)
  }
}

/// `isSwapped`: whether htmx runs the swaps out of band of this fragment, where it is a reply's. Of the templates it is
/// told which are such: one in a template is not, nor one in an element that is swapped, which is taken out before htmx
/// looks for the templates.
private func checkFragment(
  _ roots: [CheckedElement], isDocument: Bool, isTemplate: Bool, isSwapped: Bool,
  swaps: inout ReplySwaps, told: inout Set<Mistake>
) -> (refusals: [Refusal], templates: [(element: CheckedElement, isSwapped: Bool)]) {
  var fragment: [Entry] = []
  var pending = Array(entries(roots, depth: 0).reversed())
  while let entry = pending.popLast() {
    fragment.append(entry)
    if entry.element.name != "template" {
      pending += entries(entry.element.children, depth: entry.depth + 1).reversed()
    }
  }
  let idCounts = Dictionary(
    fragment.flatMap(\.element.ids).map { ($0, 1) }, uniquingKeysWith: +)
  var page = PageState(labels: PageLabels(fragment), judgesNames: !isTemplate)
  let ids = Set(idCounts.keys)
  var refusals: [Refusal] = []
  var referenceRefusals: [Refusal] = []
  var templates: [(element: CheckedElement, isSwapped: Bool)] = []
  var ancestors: [CheckedElement] = []
  var ruledAncestors: [CheckedElement] = []
  var ruledDepths: [Int] = []
  var segments: [PathSegment] = []
  for entry in fragment {
    ancestors.removeLast(ancestors.count - entry.depth)
    while let depth = ruledDepths.last, depth >= entry.depth {
      ruledDepths.removeLast()
      ruledAncestors.removeLast()
    }
    segments.removeLast(segments.count - entry.depth)
    segments.append(
      isDocument && entry.depth == 0
        ? PathSegment(withID: "html", withoutID: "html")
        : pathSegment(entry, idCounts: idCounts))
    do {
      // A document's path starts at head or body: every path would start with html.
      let visit = Visit(
        element: entry.element, ancestors: ancestors, ruledAncestors: ruledAncestors,
        segments: isDocument && entry.depth > 0 ? segments.dropFirst() : segments[...])
      for refused in entry.element.refused where told.insert(refused.mistake).inserted {
        refusals.append(Refusal(visit, refused))
      }
      let lostSwap = isSwapped ? swaps.judge(entry.element) : nil
      refusals += pageRules(
        visit, page: &page, lostSwap: lostSwap, isDocument: isDocument
      ).map { Refusal(visit, $0) }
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
      let isRead =
        isSwapped && !isTemplate && !ancestors.contains { $0.has(swapOOBName) }
      templates.append((entry.element, isRead))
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
  init(_ visit: Visit, _ refused: InitRefusal) {
    self.init(refused, path: visit.path, pathWithoutIDs: visit.pathWithoutIDs)
  }

  /// A kit's refusal standing in no element: its path is empty.
  init(_ refused: InitRefusal) {
    self.init(refused, path: "", pathWithoutIDs: "")
  }

  private init(_ refused: InitRefusal, path: String, pathWithoutIDs: String) {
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
  var ids: Set<ByteText> = []
  var columnGroups = ColumnGroups()
  var visibleMains = 0
  var bases = 0
}

/// Decision 61: `withoutID` names the element by its place alone, as its id may be a page's data.
struct PathSegment {
  let withID: String
  let withoutID: String
}

private func pathSegment(_ entry: Entry, idCounts: [ByteText: Int]) -> PathSegment {
  let element = entry.element
  let withoutID = element.name + (entry.place.map { ":nth-of-type(\($0))" } ?? "")
  guard let id = element["id"], idCounts[id] == 1 else {
    return PathSegment(withID: withoutID, withoutID: withoutID)
  }
  return PathSegment(withID: element.name + "#" + id.text, withoutID: withoutID)
}

let nestingFix = "a page nests tens of elements: build the deep levels as a list of siblings"
