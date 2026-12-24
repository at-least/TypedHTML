import Foundation

enum ValueKind: Equatable {
  case text
  case boolean
  /// A state and its negation (`"true"` and `"false"`, `"on"` and `"off"`, `"yes"` and `"no"`): a `Bool?`, as absent
  /// and off differ (decision 24).
  case keywordPair(on: String, off: String)
  case integer
  case url
  /// A URL that the table says is not empty: a blank one is an error of the page (decision 67).
  case filledURL
  case urls
  case id
  case ids
  case classes
  case languageTag
  case words
  case formName
  case keyword([String])
  case keywords([String])
  /// Decision 7.
  case alt
  /// Decision 55: the button's command keywords, or a custom command beginning with "--" (`ButtonCommand`).
  case command([String])
  /// Decision 70.
  case autocomplete
}

struct AttributeRow {
  let name: String
  let elements: [String]
  let isGlobal: Bool
  let value: String
  let kind: ValueKind
}

enum Children: Equatable {
  case flow
  case phrasing
  case text
  case nothing
  case transparent
}

struct Attribute {
  let name: String
  let kind: ValueKind
  let isRequired: Bool
  let enumName: String
}

struct Element {
  let name: String
  let description: String
  let categories: Set<String>
  let children: Children
  let attributes: [Attribute]
  let globalOverrides: [String: Attribute]
  let structure: Structure?
  let parents: [String]
  let allowance: ARIAAllowance
  /// Decision 28.
  let refusedAttributes: [(name: String, fix: String)]
}

struct AttributeChoice {
  var typed: [Attribute] = []
  var eventHandlers: [String] = []
  var notEmitted: [String] = []
  var rowless: [String] = []
}

struct Skipped {
  let name: String
  let reason: String
}

struct Spec {
  var elements: [Element] = []
  var unmapped: [Skipped] = []
  var openKeywordLists: [String] = []
  var attributeRows: [AttributeRow] = []
  var rowless: [String] = []
  var eventHandlers: [String] = []
  var notEmittedElements: [String] = []
  var notEmittedAttributes: [String] = []
  var indexElements: Set<String> = []
  var caseNames: [[String]: [String]] = [:]

  let htmlARIARows: [HTMLARIATableRow]
  let emitted: Emitted

  init(_ inputs: Inputs) throws {
    emitted = try Emitted(
      elementsSource: inputs.gomponentsElements, attributesSource: inputs.gomponentsAttributes)
    let inputTypes = try inputTypeKeywords(in: inputs.input)
    let olTypes = try olTypeStates(in: inputs.groupingContent)
    caseNames[olTypes.map(\.keyword)] = olTypes.map { lowerCamel($0.state) }
    attributeRows = try tableRows(captioned: "List of attributes", in: inputs.indices).map {
      Self.attributeRow($0, inputTypes: inputTypes)
    }
    let elementRows = try elementTableRows(in: inputs.indices)
    indexElements = Set(elementRows.flatMap { $0[0].codes })
    htmlARIARows = try htmlARIATableRows(
      in: inputs.htmlARIA, elements: indexElements, inputTypes: inputTypes)
    let phrasingNames = Set(
      elementRows.filter { $0[2].items.contains("phrasing") }.flatMap { $0[0].codes })
    for row in elementRows {
      let names = row[0].codes
      guard !names.isEmpty else {
        unmapped.append(Skipped(name: row[0].text, reason: "the row names no element"))
        continue
      }
      for name in names {
        try classify(name: name, row: row, phrasingNames: phrasingNames)
      }
    }
    let built = Set(elements.map(\.name))
    for row in attributeRows
    where row.value.hasPrefix("\"") && row.kind == .text && emitted.attributes.contains(row.name) {
      let users = row.elements.filter(built.contains)
      if !users.isEmpty {
        openKeywordLists.append("\(row.name) (\(users.joined(separator: ", ")))")
      }
    }
  }

  private mutating func classify(name: String, row: [Cell], phrasingNames: Set<String>) throws {
    if let reason = handSkipped[name] {
      unmapped.append(Skipped(name: name, reason: reason))
      return
    }
    guard emitted.elements.contains(name) else {
      notEmittedElements.append(name)
      return
    }
    // A starred category holds only under a condition (`link` is phrasing only in the body), so it is not typed;
    // `a`, `ins` and `del` (phrasing*) are decision 4's two types each.
    let categories = Set(row[2].items).intersection(["flow", "phrasing", "metadata"])
    let childCodes = Set(row[4].codes)
    // A phrasing element named beside phrasing or transparent children (`map`'s `area`) is phrasing content already.
    let childItems = row[4].items.map { $0.hasSuffix("*") ? String($0.dropLast()) : $0 }.filter {
      !(childCodes.contains($0) && phrasingNames.contains($0))
    }
    let elementKinds = childItems.filter { childCodes.contains($0) || $0.hasSuffix("elements") }
    // A starred parent of several types (`div*`: a div in a dl, or a select's) holds the element only as one of them,
    // which names its own parent (`DlDiv`), so that parent is left out.
    let parents = row[3].items.compactMap { item -> String? in
      let parent = item.hasSuffix("*") ? String(item.dropLast()) : item
      guard let variants = structures[parent] else { return nil }
      return item.hasSuffix("*") && variants.count > 1 ? nil : parent
    }
    if let variants = structures[name] {
      for structure in variants {
        let choice = chooseAttributes(
          row[5].codes, own: structure.attributes, of: name, required: structure.required)
        record(choice)
        let typed = choice.typed
        elements.append(
          Element(
            name: name, description: row[1].text, categories: categories, children: .nothing,
            attributes: typed, globalOverrides: globalOverrides(of: name), structure: structure,
            parents: structure.parents ?? parents,
            allowance: try ariaAllowance(for: name, rows: htmlARIARows),
            refusedAttributes: try refused(
              row[5].codes, of: name, typed: typed, structure: structure)))
      }
      return
    }
    guard elementKinds.isEmpty else {
      unmapped.append(
        Skipped(
          name: name, reason: "children \"\(row[4].text)\" name element kinds: give it a Structure")
      )
      return
    }
    let children: Children
    switch childItems {
    case ["flow"]: children = .flow
    case ["phrasing"]: children = .phrasing
    case ["text"]: children = .text
    case ["empty"]: children = .nothing
    case ["transparent"]: children = .transparent
    default:
      unmapped.append(Skipped(name: name, reason: "children \"\(row[4].text)\" map to no category"))
      return
    }
    let choice = chooseAttributes(row[5].codes, own: nil, of: name, required: [])
    record(choice)
    let typed = choice.typed
    elements.append(
      Element(
        name: name, description: row[1].text, categories: categories, children: children,
        attributes: typed, globalOverrides: globalOverrides(of: name), structure: nil,
        parents: parents, allowance: try ariaAllowance(for: name, rows: htmlARIARows),
        refusedAttributes: try refused(row[5].codes, of: name, typed: typed, structure: nil)))
  }

  private mutating func record(_ choice: AttributeChoice) {
    eventHandlers += choice.eventHandlers
    for dropped in choice.notEmitted where !notEmittedAttributes.contains(dropped) {
      notEmittedAttributes.append(dropped)
    }
    rowless += choice.rowless
  }

  /// A typed attribute is refused too, as its parameter writes it (decision 28).
  private func refused(
    _ names: [String], of name: String, typed: [Attribute], structure: Structure?
  ) throws -> [(name: String, fix: String)] {
    var refused: [(name: String, fix: String)] = []
    for attribute in names where !attribute.hasPrefix("on") {
      if let omitted = omittedAttributes.first(where: {
        $0.element == name && $0.attribute == attribute
      }) {
        refused.append((attribute, omitted.fix))
      } else if typed.contains(where: { $0.name == attribute }) {
        refused.append((attribute, "pass it as \(lowerCamel(attribute)):"))
      } else if emitted.attributes.contains(attribute) {
        let sibling = structures[name]?.first { variant in
          variant.typeName != structure?.typeName && variant.attributes?.contains(attribute) ?? true
        }
        guard let sibling else {
          throw SpecError(
            description:
              "\(name)'s \(attribute) is emitted, but no type of \(name) takes it: name its fix in Spec.refused"
          )
        }
        let other = sibling.typeName ?? typeName(name)
        refused.append(
          (attribute, "only \(other) takes it, as \(other)(\(lowerCamel(attribute)):)"))
      }
    }
    for (global, fix) in (structure?.omittedGlobals ?? [:]).sorted(by: { $0.key < $1.key }) {
      refused.append((global, fix))
    }
    return refused
  }

  private func chooseAttributes(
    _ rowNames: [String], own: [String]?, of name: String, required structureRequired: Set<String>
  ) -> AttributeChoice {
    var choice = AttributeChoice()
    var names = own ?? []
    if own == nil {
      for attribute in rowNames {
        if attribute.hasPrefix("on") {
          choice.eventHandlers.append("\(name)'s \(attribute)")
        } else if !omittedAttributes.contains(where: {
          $0.element == name && $0.attribute == attribute
        }) {
          names.append(attribute)
        }
      }
    }
    for attribute in names {
      guard emitted.attributes.contains(attribute) else {
        choice.notEmitted.append("\(name)'s \(attribute)")
        continue
      }
      let required =
        structureRequired.contains(attribute)
        || requiredAttributes.contains { $0.element == name && $0.attribute == attribute }
      guard
        let found = attributeRows.first(where: {
          $0.name == attribute && $0.elements.contains(name)
        })
      else {
        choice.rowless.append("\(name)'s \(attribute)")
        choice.typed.append(
          Attribute(name: attribute, kind: .text, isRequired: required, enumName: ""))
        continue
      }
      let kind: ValueKind =
        name == "img" && attribute == "alt"
        ? .alt
        : wordsAttributes.contains { $0.element == name && $0.attribute == attribute }
          ? .words : found.kind
      choice.typed.append(
        Attribute(name: attribute, kind: kind, isRequired: required, enumName: enumName(for: found))
      )
    }
    return choice
  }

  private func globalOverrides(of name: String) -> [String: Attribute] {
    var overrides: [String: Attribute] = [:]
    for global in globalAttributes {
      let shared = globalAttribute(global.name).kind
      // `link`'s, `abbr`'s and `dfn`'s title rows say what their title means, not another value set.
      if let own = attributeRows.first(where: {
        $0.name == global.name && $0.elements.contains(name)
      }),
        own.kind != shared && !(shared == .words && own.kind == .text)
      {
        overrides[global.name] = Attribute(
          name: global.name, kind: own.kind, isRequired: false, enumName: enumName(for: own))
      }
    }
    return overrides
  }

  func globalAttribute(_ name: String) -> Attribute {
    let row = attributeRows.first { $0.name == name && $0.isGlobal }
    let kind = globalAttributes.first { $0.name == name }?.kind ?? row?.kind ?? .text
    return Attribute(name: name, kind: kind, isRequired: false, enumName: upperCamel(name))
  }

  private func enumName(for row: AttributeRow) -> String {
    let rows = attributeRows.filter { $0.name == row.name }.count
    if rows > 1 && !row.isGlobal && row.elements.count == 1
      || foundationEnumNames.contains(upperCamel(row.name))
    {
      return upperCamel(row.elements[0]) + upperCamel(row.name)
    }
    return upperCamel(row.name)
  }

  private static func attributeRow(_ row: [Cell], inputTypes: [String]) -> AttributeRow {
    let value = row[3].text
    // form-control-infrastructure.html, the name attribute: "its value must not be the empty string or isindex".
    let isFormControlName =
      row[0].text == "name"
      && row[2].text.hasPrefix("Name of the element to use for form submission")
    return AttributeRow(
      name: row[0].text, elements: row[1].codes, isGlobal: row[1].text.contains("HTML elements"),
      value: value,
      kind: isFormControlName ? .formName : valueKind(value, inputTypes: inputTypes))
  }

  static func valueKind(_ value: String, inputTypes: [String]) -> ValueKind {
    let value = value.hasSuffix("*") ? String(value.dropLast()) : value
    if value == "Boolean attribute" { return .boolean }
    if value == "ID" { return .id }
    if value == "Autofill field name and related tokens" { return .autocomplete }
    if value == "input type keyword" { return .keyword(inputTypes) }
    if value.contains("space-separated tokens") {
      if value.hasSuffix("consisting of IDs") { return .ids }
      if value.hasSuffix("consisting of valid non-empty URLs") { return .urls }
      let quoted = quotedKeywords(value)
      return quoted.isEmpty ? .text : .keywords(quoted)
    }
    if value.hasPrefix("\"") {
      // `"a"; "b"; the empty string`: the empty string is a synonym of one keyword and is left out. `a
      // custom command keyword` last is `ButtonCommand`'s list (decision 55); any other item opens the list, which is
      // then text.
      let items = value.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter
      {
        !$0.isEmpty && $0 != "the empty string"
      }
      if items.last == "a custom command keyword" {
        return .command(items.dropLast().map { String($0.dropFirst().dropLast()) })
      }
      guard items.allSatisfy({ $0.hasPrefix("\"") && $0.hasSuffix("\"") && $0.count > 2 }) else {
        return .text
      }
      let keywords = items.map { String($0.dropFirst().dropLast()) }
      if keywordPairs.contains(keywords) { return .keywordPair(on: keywords[0], off: keywords[1]) }
      return .keyword(keywords)
    }
    if value.hasPrefix("Valid integer") || value.hasPrefix("Valid non-negative integer") {
      return .integer
    }
    if value.hasPrefix("Valid BCP 47 language tag") { return .languageTag }
    if value.hasPrefix("Valid URL") { return .url }
    if value.hasPrefix("Valid non-empty URL") { return .filledURL }
    return .text
  }

  private static func quotedKeywords(_ value: String) -> [String] {
    value.split(separator: "\"", omittingEmptySubsequences: false).enumerated().compactMap {
      index, piece in
      index % 2 == 1 && !piece.isEmpty ? String(piece) : nil
    }
  }
}

/// A nil kind is the attributes table's. `hidden`'s `until-found` is not typed; `title` is `Words`, as dom.html's
/// empty title, "no advisory information", is not written (decision 42).
let globalAttributes: [(name: String, kind: ValueKind?)] = [
  ("id", .id), ("class", .classes), ("hidden", .boolean), ("lang", nil), ("title", .words),
  ("tabindex", nil), ("dir", nil), ("autocapitalize", nil), ("autocorrect", nil),
  ("autofocus", nil),
  ("contenteditable", nil), ("draggable", nil), ("enterkeyhint", nil), ("inert", nil),
  ("inputmode", nil), ("nonce", nil), ("popover", nil), ("spellcheck", nil), ("translate", nil),
]

let omittedGlobalAttributes: [String: String] = [
  "accesskey":
    "its shortcuts collide with those of the browser and of screen readers, and no site of the evidence uses one",
  "customelementregistry": "custom elements are not built",
  "headingoffset": "new to the specification; no site uses it",
  "headingreset": "new to the specification; no site uses it",
  "is": "customized built-in elements are not built",
  "itemid": "microdata: a site gives structured data as JSON-LD in an InlineScript",
  "itemprop": "microdata: a site gives structured data as JSON-LD in an InlineScript",
  "itemref": "microdata: a site gives structured data as JSON-LD in an InlineScript",
  "itemscope": "microdata: a site gives structured data as JSON-LD in an InlineScript",
  "itemtype": "microdata: a site gives structured data as JSON-LD in an InlineScript",
  "slot": "shadow trees are not built",
  "style": "styles belong in the stylesheet, where a class names them",
  "writingsuggestions": "new to the specification; no site uses it",
]

/// `Method` is the Objective-C runtime's, which Foundation re-exports; found as `suffixedNames` were.
let foundationEnumNames: Set<String> = ["Method"]

let keywordPairs: Set<[String]> = [["true", "false"], ["on", "off"], ["yes", "no"]]

let twoTypeElements: Set<String> = ["a", "ins", "del"]

/// The index does not say which: form-elements.html, `meter`'s `value`: "The value attribute must be specified";
/// media.html, `track`'s `src`: "This attribute must be present"; `img`'s `alt` is decision 7.
let requiredAttributes: [(element: String, attribute: String)] = [
  ("img", "alt"), ("meter", "value"), ("track", "src"),
]

/// Never empty (decision 42). input.html, the image button's alt: "must contain a non-empty string giving the label";
/// media.html, the track's label: "if the attribute is present, must not be the empty string"; form-elements.html,
/// the optgroup's label: "gives the name of the group".
let wordsAttributes: [(element: String, attribute: String)] = [
  ("input", "alt"), ("optgroup", "label"), ("track", "label"),
]

let handSkipped: [String: String] = [
  "title": "Head writes it from its required title (decision 19)",
  "selectedcontent":
    "a button in a select, where the button and its selectedcontent are not built (decision 22)",
  "svg":
    "the subset of SVG sites draw, chosen by hand in Sources/generate/SVGTable.swift (decision 30)",
]

/// parsing.html, "in body": the start tag after which "if the next token is a U+000A LINE FEED (LF) character token, then
/// ignore that token" (decision 12); `listing`, the third, is obsolete and not emitted.
let newlineDroppingElements: Set<String> = ["pre", "textarea"]

/// syntax.html's void elements: the index says only that their children are empty.
let voidElements: Set<String> = [
  "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track",
  "wbr",
]

/// From input.html's keyword table: the index says only "input type keyword".
func inputTypeKeywords(in page: String) throws -> [String] {
  guard let table = page.range(of: "id=attr-input-type-keywords"),
    let end = page.range(of: "</table>", range: table.upperBound..<page.endIndex)
  else {
    throw SpecError(description: "spec: input.html has no table with id attr-input-type-keywords")
  }
  var keywords: [String] = []
  var rest = page[table.upperBound..<end.lowerBound]
  while let anchor = rest.range(of: "attr-input-type-") {
    rest = rest[anchor.upperBound...]
    guard let suffix = rest.range(of: "-keyword") else { break }
    let keyword = String(rest[..<suffix.lowerBound])
    if !keywords.contains(keyword) { keywords.append(keyword) }
    rest = rest[suffix.upperBound...]
  }
  return keywords
}

/// The index gives the keywords alone, and `a` and `A` are one Swift name lowercased: grouping-content.html's states
/// name them (`a` is `lower-alpha`).
func olTypeStates(in page: String) throws -> [(keyword: String, state: String)] {
  var states: [(keyword: String, state: String)] = []
  var rest = page[...]
  while let anchor = rest.range(of: "id=attr-ol-type-keyword-") {
    rest = rest[anchor.upperBound...]
    guard let space = rest.firstIndex(of: " "), let code = rest.range(of: "<code>"),
      let end = rest.range(of: "</code>")
    else { break }
    states.append(
      (keyword: String(rest[code.upperBound..<end.lowerBound]), state: String(rest[..<space])))
    rest = rest[end.upperBound...]
  }
  guard !states.isEmpty else {
    throw SpecError(description: "spec: grouping-content.html has no ids attr-ol-type-keyword-")
  }
  return states
}

func elementTableRows(in page: String) throws -> [[Cell]] {
  let rows = try tableRows(captioned: "List of elements", in: page)
  if let short = rows.first(where: { $0.count < 6 }) {
    throw SpecError(
      description:
        "spec: indices.html: the List of elements row \"\(short.first?.text ?? "")\" has \(short.count) cells, where 6 are read: the page changed shape; read its new columns in Sources/generate/Spec.swift"
    )
  }
  return rows
}
