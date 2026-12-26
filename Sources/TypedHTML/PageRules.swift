internal import AttributeRules

// Decision 33. "whole document" marks a rule judged only on a `Document`.

/// When an element of indices.html's interactive content is interactive.
enum InteractiveCondition: Sendable {
  case always
  case hrefPresent
  case controlsPresent
  case usemapOrControlsPresent
  case typeNotHidden

  func holds(for element: CheckedElement) -> Bool {
    switch self {
    case .always: true
    case .hrefPresent: element.has("href")
    case .controlsPresent: element.has("controls")
    case .usemapOrControlsPresent: element.has("usemap") || element.has("controls")
    case .typeNotHidden: element["type"] != "hidden"
    }
  }
}

struct ARIARoleAttributes: Sendable {
  let supported: Set<String>
  let prohibited: Set<String>
}

/// One row of ARIA in HTML's rules table.
struct HTMLARIARule: Sendable {
  let implicitRole: String?
  let roles: AllowedRoles
  let aria: AllowedARIA
}

enum AllowedRoles: Sendable {
  case any
  case noRole
  case only(Set<String>)
  /// The row's roles hang on what the check does not model (a table's or a list's role).
  case notJudged
}

enum AllowedARIA: Sendable {
  case noAttributes
  case onlyHidden
  /// `applicableRole`: "any aria-* attributes applicable to the textbox role"; `extra`: "Global aria-* attributes
  /// and aria-disabled attribute"; naming prohibited, `aria-label` and `aria-labelledby` need an explicit role.
  case forRole(namingProhibited: Bool, applicableRole: String?, extra: Set<String>)
}

/// Decision 61: a rule broken, its value apart from its words, and the fix.
struct Broken {
  let text: RefusalText
  let fix: Wording

  init(_ rule: Wording, fix: Wording) {
    text = RefusalText(rule)
    self.fix = fix
  }

  init(_ subject: Wording, _ value: RefusedValue, _ rest: Wording, fix: Wording) {
    text = RefusalText(subject, value, rest)
    self.fix = fix
  }
}

/// `lostSwap`: the refusal of the element's swap out of band (decision 49).
func pageRules(
  _ visit: Visit, page: inout PageState, lostSwap: Broken?, isDocument: Bool
) -> [Broken] {
  var broken = descendantRules(visit, labels: page.labels)
  broken += mainRules(visit, page: &page, isDocument: isDocument)
  broken += structureRules(visit, page: &page)
  broken += ariaRules(visit)
  broken += nameRules(visit, page: page, isDocument: isDocument)
  if let lostSwap { broken.append(lostSwap) }
  // dom.html, "The id attribute": "must be unique amongst all the IDs in the element's tree". Not said of a swap that is
  // refused, as this fix would have it swap another element.
  for id in visit.element.ids where !page.ids.insert(id).inserted && lostSwap == nil {
    broken.append(
      Broken(
        "id", .quoted(id.text), " written twice",
        fix: "give each element an id of its own, or build it from what makes the element unique"))
  }
  return broken
}

private struct DescendantRule: Sendable {
  let ancestors: Set<String>
  let refuses: @Sendable (CheckedElement) -> String?
}

private func named(_ names: Set<String>) -> @Sendable (CheckedElement) -> String? {
  { names.contains($0.name) ? "<\($0.name)>" : nil }
}

private func isInteractive(_ element: CheckedElement) -> Bool {
  interactiveContent[element.name]?.holds(for: element) ?? false
}

private func headerFooterSectioningHeading(_ element: CheckedElement) -> String? {
  if ["header", "footer"].contains(element.name) { return "<\(element.name)>" }
  if sectioningContent.contains(element.name) { return "sectioning content" }
  if headingContent.contains(element.name) { return "heading content" }
  return nil
}

private let descendantRuleTable: [DescendantRule] = [
  // text-level-semantics.html, the a element.
  DescendantRule(ancestors: ["a"], refuses: named(["a"])),
  DescendantRule(ancestors: ["a"], refuses: { isInteractive($0) ? "interactive content" : nil }),
  DescendantRule(
    ancestors: ["a"], refuses: { $0.has("tabindex") ? "an element with tabindex" : nil }),
  // form-elements.html, the button element.
  DescendantRule(
    ancestors: ["button"], refuses: { isInteractive($0) ? "interactive content" : nil }),
  DescendantRule(
    ancestors: ["button"], refuses: { $0.has("tabindex") ? "an element with tabindex" : nil }),
  // forms.html, the form element.
  DescendantRule(ancestors: ["form"], refuses: named(["form"])),
  // forms.html, the label element (the labelable ones: labelRules).
  DescendantRule(ancestors: ["label"], refuses: named(["label"])),
  // sections.html, the header and footer elements.
  DescendantRule(ancestors: ["header", "footer"], refuses: named(["header", "footer"])),
  // sections.html, the address element.
  DescendantRule(
    ancestors: ["address"],
    refuses: { element in
      if ["header", "footer", "address"].contains(element.name) { return "<\(element.name)>" }
      if sectioningContent.contains(element.name) { return "sectioning content" }
      return headingContent.contains(element.name) ? "heading content" : nil
    }),
  // tables.html, the th element, and grouping-content.html, the dt element.
  DescendantRule(ancestors: ["th", "dt"], refuses: headerFooterSectioningHeading),
  // tables.html, the caption element.
  DescendantRule(ancestors: ["caption"], refuses: named(["table"])),
  // text-level-semantics.html, the dfn element; form-elements.html, the progress and meter elements.
  DescendantRule(ancestors: ["dfn"], refuses: named(["dfn"])),
  DescendantRule(ancestors: ["progress"], refuses: named(["progress"])),
  DescendantRule(ancestors: ["meter"], refuses: named(["meter"])),
  // media.html, the video and audio elements.
  DescendantRule(ancestors: ["video", "audio"], refuses: named(["video", "audio"])),
  // scripting.html, the noscript element.
  DescendantRule(ancestors: ["noscript"], refuses: named(["noscript"])),
]

/// The walk keeps these ancestors apart (`Visit.ruledAncestors`), so the rules every element meets cost no step per
/// other ancestor.
let ruledAncestorNames = Set(descendantRuleTable.flatMap(\.ancestors) + ["label"])

private func descendantRules(_ visit: Visit, labels: PageLabels) -> [Broken] {
  var broken: [Broken] = []
  let element = visit.element
  var judged: Set<Int> = []
  for ancestor in visit.ruledAncestors.reversed() {
    for (index, rule) in descendantRuleTable.enumerated()
    where rule.ancestors.contains(ancestor.name) && !judged.contains(index) {
      guard let what = rule.refuses(element) else { continue }
      judged.formUnion(
        descendantRuleTable.indices.filter {
          descendantRuleTable[$0].ancestors.contains(ancestor.name)
        })
      broken.append(
        Broken(
          "\(code: what) inside <\(code: ancestor.name)>",
          fix: "move the <\(code: element.name)> out of the <\(code: ancestor.name)>"))
      break
    }
  }
  broken += labelRules(visit, labels: labels)
  return broken
}

/// forms.html, the label element.
private func labelRules(_ visit: Visit, labels: PageLabels) -> [Broken] {
  let element = visit.element
  guard isLabelable(element), let label = labelAround(visit) else { return [] }
  if let target = label["for"] {
    guard element["id"] != target else { return [] }
    return [
      Broken(
        "<\(code: element.name)> inside a <label> for another element", .quoted(target.text), "",
        fix: "move the <\(code: element.name)> out of the label, or point the label's for: at it")
    ]
  }
  guard labels.firstControl(in: label) !== element else { return [] }
  return [
    Broken(
      "a second labelable <\(code: element.name)> inside one <label>",
      fix: "move the <\(code: element.name)> out of the label: a label labels one control")
  ]
}

/// input.html: an input is labelable only "If the type attribute is not in the Hidden state".
func isLabelable(_ element: CheckedElement) -> Bool {
  labelableElements.contains(element.name)
    && !(element.name == "input" && element["type"] == "hidden")
}

/// grouping-content.html, the main element: "A document must not have more than one main element that does not
/// have the hidden attribute specified" (whole document), and "a hierarchically correct main element is one whose
/// ancestor elements are limited to html, body, div, form without an accessible name, and autonomous custom
/// elements".
private func mainRules(_ visit: Visit, page: inout PageState, isDocument: Bool) -> [Broken] {
  guard visit.element.name == "main" else { return [] }
  var broken: [Broken] = []
  if let wrong = visit.ancestorsNearestFirst.first(where: { ancestor in
    !["html", "body", "div"].contains(ancestor.name)
      && !(ancestor.name == "form" && !hasNamingAttribute(ancestor))
  }) {
    broken.append(
      Broken(
        "<main> inside <\(code: wrong.name)>",
        fix:
          "a main stands only in body, div or an unnamed form: move it out of the <\(code: wrong.name)>"
      ))
  }
  if isDocument && !visit.element.has("hidden") {
    page.visibleMains += 1
    if page.visibleMains == 2 {
      broken.append(
        Broken("a second visible <main>", fix: "keep one main, or give the others hidden: true"))
    }
  }
  return broken
}

/// Decisions 17 and 22.
private func structureRules(_ visit: Visit, page: inout PageState) -> [Broken] {
  let element = visit.element
  var broken: [Broken] = []
  switch element.name {
  case "img":
    // embedded-content.html, the img element.
    if !element.has("src") && !element.has("srcset") {
      broken.append(Broken("<img> without src or srcset", fix: "give it src: or srcset:"))
    }
  case "picture":
    broken += sourceRules(element)
  case "video", "audio":
    broken += defaultTrackRules(element)
  case "track":
    // media.html, the track element: srclang "must be present if the element's kind attribute is in the subtitles
    // state", which is also its missing value default.
    if trackKind(element) == "subtitles" && !element.has("srclang") {
      broken.append(
        Broken(
          "<track> of kind subtitles without srclang",
          fix: "give it attributes: [Attribute(name: \"srclang\", value: \"en\")]"))
    }
  case "th":
    broken += scopeRules(visit, columnGroups: &page.columnGroups)
  case "base":
    // semantics.html, the base element.
    page.bases += 1
    if page.bases == 2 {
      broken.append(Broken("a second <base>", fix: "keep one base element"))
    }
  default:
    break
  }
  return broken
}

/// embedded-content.html, the source element in a picture.
private func sourceRules(_ picture: CheckedElement) -> [Broken] {
  var broken: [Broken] = []
  let children = picture.children
  for (index, source) in children.enumerated() where source.name == "source" {
    let following = children.dropFirst(index + 1)
    guard
      following.contains(where: { $0.name == "source" || ($0.name == "img" && $0.has("srcset")) })
    else { continue }
    let media = Array((source["media"] ?? "").asciiLowercased.text.utf8)
    let trimmed = media.drop(while: isASCIIWhitespace).reversed().drop(while: isASCIIWhitespace)
    guard (trimmed.isEmpty || Array(trimmed.reversed()) == Array("all".utf8)) && !source.has("type")
    else { continue }
    broken.append(
      Broken(
        "<source> \(index + 1) is followed by another source but has no media or type, so the ones after it are never chosen",
        fix: "give it type:, or attributes: [Attribute(name: \"media\", value: …)]"))
  }
  return broken
}

/// media.html: `kind` is an enumerated attribute, whose keyword is matched with ASCII case ignored
/// (common-microsyntaxes.html), and its missing value default is the subtitles state. No parameter writes it, so it is
/// as a page's `Attribute` gave it.
private func trackKind(_ track: CheckedElement) -> ByteText {
  track["kind"]?.asciiLowercased ?? "subtitles"
}

/// media.html, the track element.
private func defaultTrackRules(_ media: CheckedElement) -> [Broken] {
  var seen: Set<ByteText> = []
  var broken: [Broken] = []
  for track in media.children where track.name == "track" && track.has("default") {
    let kind = trackKind(track)
    let group = kind == "captions" ? "subtitles" : kind
    guard ["subtitles", "descriptions", "chapters"].contains(group) else { continue }
    if !seen.insert(group).inserted {
      let kinds = group == "subtitles" ? "subtitles or captions" : group
      broken.append(
        Broken(
          "a second default <track> of kind \(code: kinds.text) in one <\(code: media.name)>",
          fix: "mark one of them default"))
    }
  }
  return broken
}

/// tables.html, the th element.
private func scopeRules(_ visit: Visit, columnGroups: inout ColumnGroups) -> [Broken] {
  let cell = visit.element
  switch cell["scope"] {
  case "rowgroup":
    let group = visit.ancestorsNearestFirst.dropFirst().first
    guard let group, ["thead", "tbody", "tfoot"].contains(group.name) else {
      return [
        Broken(
          "<th scope=rowgroup> outside a row group",
          fix: "put its row in a Tbody, Thead or Tfoot, or give it scope: .row")
      ]
    }
    return []
  case "colgroup":
    guard let group = visit.ancestorsNearestFirst.dropFirst().first,
      let table = visit.ancestorsNearestFirst.first(where: { $0.name == "table" })
    else { return [] }
    guard !columnGroups.hold(cell, inRowsOf: group, of: table) else { return [] }
    return [
      Broken(
        "<th scope=colgroup> outside a column group",
        fix: "give the table a Colgroup over its column, or give it scope: .col")
    ]
  default:
    return []
  }
}

/// tables.html's clamps on a col's span and a cell's colspan, and on a cell's rowspan.
private let columnSpanLimit = 1_000
private let rowspanLimit = 65_534

/// The columns a col's span or a cell's colspan covers: 1 for a value absent, no number or 0.
private func columnSpan(_ value: String?) -> Int {
  max(1, nonNegativeInteger(value, upTo: columnSpanLimit) ?? 1)
}

/// common-microsyntaxes.html's rules for parsing non-negative integers: ASCII whitespace, at most one sign, then digits,
/// however many, and whatever follows them; `nil` for a value absent or an error, and `limit` for a number above it. A "-"
/// is an error whatever follows, "-0" too, which those rules read as 0: a column span and a select's size come out the
/// same for either, and a rowspan is written by an `Int` alone, which writes no "-0".
private func nonNegativeInteger(_ value: String?, upTo limit: Int) -> Int? {
  var rest = (value ?? "").utf8.drop(while: isASCIIWhitespace)
  if rest.first == UInt8(ascii: "+") { rest = rest.dropFirst() }
  let digits = rest.prefix(while: isASCIIDigit)
  guard !digits.isEmpty else { return nil }
  return digits.reduce(0) { min($0 * 10 + Int($1 - UInt8(ascii: "0")), limit) }
}

/// Which `th` of `scope: .colgroup` stand in a column of their table's column groups: each table's columns are counted
/// once and each row group's rows walked once, however many ask, and none of a table with no column group.
/// Noncopyable, so what it gathers has one owner (decision 35).
struct ColumnGroups: ~Copyable {
  /// Of each table asked for, how many columns its groups have.
  private var columns: [ObjectIdentifier: Int] = [:]
  /// Of each row group asked for, its `th` of that scope outside them.
  private var outside: [ObjectIdentifier: Set<ObjectIdentifier>] = [:]

  mutating func hold(
    _ cell: CheckedElement, inRowsOf group: CheckedElement, of table: CheckedElement
  ) -> Bool {
    let counted = columns[ObjectIdentifier(table)] ?? groupedColumns(of: table)
    columns[ObjectIdentifier(table)] = counted
    guard counted > 0 else { return false }
    let cells = outside[ObjectIdentifier(group)] ?? columnHeaders(past: counted, inRowsOf: group)
    outside[ObjectIdentifier(group)] = cells
    return !cells.contains(ObjectIdentifier(cell))
  }
}

private func groupedColumns(of table: CheckedElement) -> Int {
  table.children.filter { $0.name == "colgroup" }.reduce(0) { total, group in
    total + max(1, group.children.reduce(0) { $0 + columnSpan($1["span"]?.text) })
  }
}

/// tables.html's algorithm for processing rows, where a rowspan of 0 spans to the end of the row group, over the first
/// `columns` alone: a cell past them is past them, wherever it stands.
private func columnHeaders(
  past columns: Int, inRowsOf group: CheckedElement
) -> Set<ObjectIdentifier> {
  var found: Set<ObjectIdentifier> = []
  var covered = CoveredColumns()
  for (row, cells) in group.children.filter({ $0.name == "tr" }).enumerated() {
    var x = 0
    for cell in cells.children where cell.name == "td" || cell.name == "th" {
      x = covered.firstUncovered(from: x, in: row)
      guard x < columns else {
        if cell["scope"] == "colgroup" { found.insert(ObjectIdentifier(cell)) }
        continue
      }
      let end = x + columnSpan(cell["colspan"]?.text)
      let rowspan = nonNegativeInteger(cell["rowspan"]?.text, upTo: rowspanLimit) ?? 1
      covered.cover(
        x..<min(end, columns), through: rowspan == 0 ? Int.max : row + rowspan - 1)
      x = end
    }
  }
  return found
}

/// The last row that a cell covers in each column, as far as the cells of one row group have come: none covers one after
/// them. A table may have many more columns than a row group has cells, and many row groups. It is a binary tree, so
/// that the first column no cell covers is found without passing each covered one, whatever row each ends at.
/// Noncopyable, so what it gathers has one owner (decision 35).
private struct CoveredColumns: ~Copyable {
  /// The second half is the columns, each with its last covered row, or -1. Before it, the entry at `n` is the lesser of
  /// those at `2 * n` and `2 * n + 1`, from the root at 1. The entry at 0 is none.
  private var lastRows = [-1, -1]

  private var count: Int { lastRows.count / 2 }

  func firstUncovered(from column: Int, in row: Int) -> Int {
    guard column < count else { return column }
    var place = count + column
    while lastRows[place] >= row {
      // The largest part of the tree that begins right after this one.
      place += 1
      place >>= place.trailingZeroBitCount
      if place == 1 { return count }
    }
    while place < count {
      place *= 2
      if lastRows[place] >= row { place += 1 }
    }
    return place - count
  }

  /// `columns` is not empty. One that a cell above covers further stays covered as far: a slot of two cells is a table
  /// model error to tables.html, and is covered by each.
  mutating func cover(_ columns: Range<Int>, through row: Int) {
    while count < columns.upperBound { double() }
    var changed = (count + columns.lowerBound)...(count + columns.upperBound - 1)
    for place in changed { lastRows[place] = max(lastRows[place], row) }
    while changed.lowerBound > 1 {
      changed = (changed.lowerBound / 2)...(changed.upperBound / 2)
      for place in changed { lastRows[place] = min(lastRows[2 * place], lastRows[2 * place + 1]) }
    }
  }

  /// The tree of now is the first half of the next, each level of it beside as many columns that no cell covers.
  private mutating func double() {
    var doubled = [-1, -1]
    var level = 1
    while level <= count {
      doubled += lastRows[level..<(2 * level)]
      doubled += Array(repeating: -1, count: level)
      level *= 2
    }
    lastRows = doubled
  }
}

/// nil for an element the table has no row for (SVG's shapes).
private func htmlARIARule(for element: CheckedElement) -> HTMLARIARule? {
  switch element.name {
  case "a" where !element.has("href"):
    return htmlARIAANoHrefRule
  case "area" where !element.has("href"):
    return htmlARIAAreaNoHrefRule
  case "img":
    let named =
      element["alt"] != "" || element.has("aria-label") || element.has("aria-labelledby")
      || element.has("title")
    return named ? htmlARIAElementRules["img"] : htmlARIAImgNoNameRule
  case "input":
    let type = element["type"] ?? "text"
    let listed = ["text", "search", "tel", "url", "email"].contains(type) && element.has("list")
    return listed ? htmlARIAInputTextListRule : htmlARIAInputRules[type.text]
  case "select":
    let size = nonNegativeInteger(element["size"]?.text, upTo: 2) ?? 1
    return element.has("multiple") || size > 1
      ? htmlARIASelectMultipleRule : htmlARIAElementRules["select"]
  default:
    return htmlARIAElementRules[element.name]
  }
}

/// html-aria.html's rules table and its rule on aria-hidden, and WAI-ARIA 1.2's role characteristics.
private func ariaRules(_ visit: Visit) -> [Broken] {
  let element = visit.element
  let tag = "<\(element.name)>"
  let aria = element.attributes.values.keys.filter { $0.hasPrefix("aria-") }.sorted()
  var broken: [Broken] = []
  if element["aria-hidden"] == "true" && (element.name == "body" || isFocusable(visit)) {
    broken.append(
      Broken(
        "aria-hidden=\"true\" on \(code: element.name == "body" ? tag : "a focusable \(tag)")",
        fix: element.name == "body"
          ? "drop it: the whole page would be hidden"
          : "drop it, or take the element out of the focus order"
      ))
  }
  guard let row = htmlARIARule(for: element) else { return broken }
  let role = element["role"]?.text
  if let role {
    switch row.roles {
    case .noRole:
      broken.append(
        Broken(
          "role=\(code: role) on \(code: tag)",
          fix: "ARIA in HTML allows \(code: tag) no role: drop role:"))
    case .only(let allowed)
    where !allowed.contains(role) && !(role == "presentation" && allowed.contains("none")):
      broken.append(
        Broken(
          "role=\(code: role) on \(code: tag)",
          fix:
            "ARIA in HTML allows \(code: tag) only \(code: allowed.sorted().joined(separator: ", ")): use one, or another element"
        ))
    default:
      break
    }
  }
  switch row.aria {
  case .noAttributes:
    for name in aria {
      broken.append(
        Broken(
          "\(code: name) on \(code: tag)",
          fix: "ARIA in HTML allows \(code: tag) no aria-* attribute: drop it"))
    }
  case .onlyHidden:
    for name in aria where name != "aria-hidden" {
      broken.append(
        Broken(
          "\(code: name) on \(code: tag)",
          fix: "ARIA in HTML allows \(code: tag) only aria-hidden: drop it"))
    }
  case .forRole(let namingProhibited, let applicableRole, let extra):
    let judged = role ?? applicableRole ?? row.implicitRole
    let table = judged.flatMap { ariaRoleAttributes[$0 == "none" ? "presentation" : $0] }
    for name in aria where !extra.contains(name) {
      if let judged, let table {
        if table.prohibited.contains(name) {
          broken.append(
            Broken(
              "\(code: name) on \(code: tag) of role \(code: judged)",
              fix:
                "WAI-ARIA prohibits it on role \(code: judged): drop it, or give the element a role that takes it"
            ))
        } else if !table.supported.contains(name) {
          broken.append(
            Broken(
              "\(code: name) on \(code: tag) of role \(code: judged)",
              fix:
                "role \(code: judged) does not support it: drop it, or give the element a role that does"
            ))
        }
      } else if !ariaGlobalAttributes.contains(name) {
        broken.append(
          Broken(
            "\(code: name) on \(code: tag), which has no role",
            fix:
              "only global aria-* attributes stand here: drop it, or give the element a role that takes it"
          ))
      }
      if role == nil && namingProhibited && (name == "aria-label" || name == "aria-labelledby")
        && !(table?.prohibited.contains(name) ?? false)
      {
        broken.append(
          Broken(
            "\(code: name) on \(code: tag)",
            fix:
              "ARIA in HTML prohibits naming \(code: tag): put the text in its content, or use an element that is named"
          ))
      }
    }
  }
  return broken
}

/// html-aria.html's focusable element. Not `details` (its `summary` takes the focus) nor `img` (a usemap's areas take
/// it); `hidden`, `inert` and what is actually disabled, whatever its `tabindex`, by interaction.html's focusable area.
private func isFocusable(_ visit: Visit) -> Bool {
  let element = visit.element
  if ([element] + visit.ancestorsNearestFirst).contains(where: {
    $0.has("hidden") || $0.has("inert")
  }) {
    return false
  }
  if isDisabled([element] + visit.ancestorsNearestFirst) { return false }
  if element.has("tabindex")
    || (element.has("contenteditable") && element["contenteditable"] != "false")
  {
    return true
  }
  if element.name == "summary" { return true }
  return isInteractive(element) && !["label", "details", "img"].contains(element.name)
}

/// semantics-other.html's "actually disabled", of the first element of `path`, its ancestors after it, nearest first.
/// An option or optgroup is by its own attribute, or as the optgroup or select it stands in is. A control or a fieldset
/// is by its own, or by form-control-infrastructure.html: "is a descendant of a fieldset element whose disabled
/// attribute is specified, and is not a descendant of that fieldset element's first legend element child".
private func isDisabled(_ path: [CheckedElement]) -> Bool {
  guard let element = path.first else { return false }
  let ancestors = path.dropFirst()
  if ["option", "optgroup"].contains(element.name) {
    return element.has("disabled")
      || ["optgroup", "select"].contains(ancestors.first?.name) && isDisabled(Array(ancestors))
  }
  guard ["button", "input", "select", "textarea", "fieldset"].contains(element.name) else {
    return false
  }
  if element.has("disabled") { return true }
  var below = element
  for ancestor in ancestors {
    // Only a legend is looked for among the children, which its fieldset writes first.
    if ancestor.name == "fieldset" && ancestor.has("disabled")
      && (below.name != "legend"
        || ancestor.children.first(where: { $0.name == "legend" }) !== below)
    {
      return true
    }
    below = ancestor
  }
  return false
}

/// Decision 42: an accessible name, computed by html-aam-1.0.html, for a link, a button and a form's control. One that was
/// given and refused, by the init of what holds it or by a kit, is no missing one (`CheckedContent.givesName`). Only one
/// rendered at load is judged, as a script may write the words of one that is not; what the walk cannot read passes
/// (decision 36). A control in a label of another is refused by labelRules, whose fix moves one of the two.
private func nameRules(
  _ visit: Visit, page: borrowing PageState, isDocument: Bool
) -> [Broken] {
  let element = visit.element
  let isLink = element.name == "a" && element.has("href")
  let isControl = isControlNamedByItsLabel(element)
  guard page.judgesNames, isLink || isControl || element.name == "button",
    isRenderedAtLoad([element] + visit.ancestorsNearestFirst),
    labelRules(visit, labels: page.labels).isEmpty,
    !hasNamingAttribute(element)
  else { return [] }
  if isControl { return controlNameRule(visit, labels: page.labels, isDocument: isDocument) }
  if hasNameFromContent(element) { return [] }
  // In a fragment a button is judged by what the fragment holds: its name is nearly always its content.
  if !isLink
    && (hasNameFromALabel(visit, labels: page.labels)
      || isDocument && mayHaveALabelElsewhere(visit, labels: page.labels, isDocument: isDocument))
  {
    return []
  }
  return [
    Broken(
      "<\(code: isLink ? "a href" : "button")> with no accessible name",
      fix: "give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)"
    )
  ]
}

private func controlNameRule(_ visit: Visit, labels: PageLabels, isDocument: Bool) -> [Broken] {
  let control = visit.element
  let tag = control.name
  if hasNameFromALabel(visit, labels: labels) || hasNameFromPlaceholder(control)
    || mayHaveALabelElsewhere(visit, labels: labels, isDocument: isDocument)
  {
    return []
  }
  // An agent told to write a label where one is would write a second.
  let fix: Wording =
    if let label = labelAround(visit) ?? labels.firstLabel(ofID: control["id"]) {
      "its <label> at \(code: label.site.description) has no words, hidden ones aside: give that label text, or give the <\(code: tag)> aria: ARIA(label: …)"
    } else {
      "write a Label(for: …, children: [...]) whose for: is the <\(code: tag)>'s id: (give it one if it has none), or give the <\(code: tag)> aria: ARIA(label: …), or hidden: true where the page never shows it"
    }
  return [Broken("<\(code: tag)> with no accessible name", fix: fix)]
}

private func labelAround(_ visit: Visit) -> CheckedElement? {
  visit.ruledAncestors.last { $0.name == "label" }
}

/// By a label around it or one of its id, or by one a `Raw` writes, whatever that holds.
private func hasNameFromALabel(_ visit: Visit, labels: PageLabels) -> Bool {
  let element = visit.element
  return labelAround(visit).map { labels.words(of: $0, name: element) } == true
    || element["id"].map(labels.idsLabelledByRaw.contains) == true
    || labels.ofItsID(name: element)
}

/// Not a hidden `input`, which has no name and needs none, nor those html-aam-1.0.html names by their `value`, `alt` or
/// the browser's own word; one of type `button` with no `value` has no name and is missed. wai-aria-1.2.html requires a name of each role html-aria.html allows on
/// the others but `menu`, a `select`'s.
private func isControlNamedByItsLabel(_ element: CheckedElement) -> Bool {
  switch element.name {
  case "input":
    !["hidden", "submit", "reset", "image", "button"].contains(element["type"] ?? "text")
  case "select": element["role"] != "menu"
  case "textarea": true
  default: false
  }
}

/// html-aam-1.0.html, 4.1.1, whose elements alone a placeholder names.
private func hasNameFromPlaceholder(_ element: CheckedElement) -> Bool {
  let types: Set<ByteText> = ["text", "password", "number", "search", "tel", "email", "url"]
  guard
    element.name == "textarea"
      || element.name == "input" && types.contains(element["type"] ?? "text")
  else { return false }
  return [element["placeholder"], element["aria-placeholder"]].contains {
    $0.map { !isBlank($0.text) } ?? false
  }
}

/// Whether a label may stand where the walk does not see it (decision 36). Off a `Document`, the page around the
/// fragment may hold a label for the element's id, or the label the fragment is put into.
private func mayHaveALabelElsewhere(
  _ visit: Visit, labels: PageLabels, isDocument: Bool
) -> Bool {
  if visit.element.has("id") && (!isDocument || labels.mayNameAnyID) { return true }
  return labelAround(visit) == nil && (!isDocument || labels.mayStandAround)
}

/// accname-1.2.html's LabelledBy, AriaLabel and Tooltip steps. The text an aria-labelledby names is not computed: a
/// missed refusal at worst.
func hasNamingAttribute(_ element: CheckedElement) -> Bool {
  element.has("aria-label") || element.has("aria-labelledby") || element.has("title")
}

/// accname-1.2.html's Name From Content: the element's text, or a descendant whose steps give a name.
private func hasNameFromContent(_ element: CheckedElement) -> Bool {
  var pending = [element]
  while let node = pending.popLast() {
    if node.content.givesName { return true }
    for child in node.children {
      switch nameStep(child) {
      case .some(true): return true
      case .some(false): continue
      case .none: pending.append(child)
      }
    }
  }
  return false
}

/// accname-1.2.html's steps for one descendant, nil when its name comes from its own content. A `Raw` may hold text the
/// walk cannot read, so it gives a name.
func nameStep(_ node: CheckedElement) -> Bool? {
  if node.name == CheckedElement.raw { return true }
  if ["template", "datalist"].contains(node.name) || node.has("hidden")
    || node["aria-hidden"] == "true"
  {
    return false
  }
  // Its Embedded Control step reads the value of a range "where the user can adjust the embedded control's value".
  if ["slider", "spinbutton"].contains(node["role"])
    && (node.has("aria-valuetext") || node.has("aria-valuenow"))
  {
    return true
  }
  if hasNamingAttribute(node) { return true }
  if node.name == "img" { return (node["alt"] ?? "") != "" || node.attributes.isAltRefused }
  return nil
}

/// interaction.html, popover.html (hidden until shown) and interactive-elements.html. `path` is the element, then its
/// ancestors, nearest first.
func isRenderedAtLoad(_ path: [CheckedElement]) -> Bool {
  if path.contains(where: {
    $0.has("hidden") || $0.has("inert") || $0.has("popover") || $0["aria-hidden"] == "true"
  }) {
    return false
  }
  for index in path.indices.dropFirst() where !path[index].has("open") {
    switch path[index].name {
    case "dialog": return false
    case "details" where path[index - 1].name != "summary": return false
    default: continue
    }
  }
  return true
}

/// Whole document. browsing-the-web.html's indicated part.
func referenceRule(_ visit: Visit, ids: Set<ByteText>) -> [Broken] {
  var broken: [Broken] = []
  for reference in visit.element.attributes.references
  where !ids.contains(ByteText(reference.id.value)) {
    broken.append(
      Broken(
        "\(code: reference.attribute) names id", .quoted(reference.id.value),
        ", which no element has",
        fix: "give the element it means that id, or drop the reference"))
  }
  if let href = visit.element["href"]?.text, href.unicodeScalars.first == "#" {
    let fragment = String(href.unicodeScalars.dropFirst())
    let decoded = percentDecoded(fragment)
    guard
      !fragment.isEmpty && !ids.contains(ByteText(fragment)) && !ids.contains(ByteText(decoded))
        && ByteText(decoded).asciiLowercased != "top"
    else { return broken }
    broken.append(
      Broken(
        "href", .quoted(href), " names an id no element has",
        fix: "give the element it means the id it names, percent-decoded, or link elsewhere"))
  }
  return broken
}

/// url.html's percent-decode ("%" and two ASCII hex digits), its bytes then read as UTF-8.
private func percentDecoded(_ text: String) -> String {
  let bytes = Array(text.utf8)
  var out: [UInt8] = []
  var index = 0
  while index < bytes.count {
    if bytes[index] == UInt8(ascii: "%"), index + 2 < bytes.count,
      let high = hexDigitValue(bytes[index + 1]), let low = hexDigitValue(bytes[index + 2])
    {
      out.append(high << 4 | low)
      index += 3
    } else {
      out.append(bytes[index])
      index += 1
    }
  }
  return String(decoding: out, as: UTF8.self)
}
