import Foundation

/// What form-control-infrastructure.html says of `autocomplete` (decision 70): its "autofill detail tokens", the table
/// of fields after them, and the controls each control group holds.
struct Autofill {
  let addresses: [String]
  let contacts: [String]
  /// In the order of the detail tokens' two lists.
  let fields: [Field]

  struct Field: Equatable {
    let name: String
    /// Whether one of `contacts` may stand before it.
    let takesContact: Bool
    /// The keywords of the `input` types it is appropriate for; a `select` and a `textarea` are for each.
    let inputTypes: [String]
  }

  init(formControls page: String, input: String) throws {
    let lists = try Self.detailTokens(in: page)
    addresses = lists[0]
    contacts = lists[2]
    let groupOfField = try Self.controlGroups(in: page)
    let typesOfGroup = try Self.inputTypes(in: page, keywordOfState: Self.inputStates(in: input))
    let named = Set(lists[1] + lists[3])
    let described = Set(groupOfField.keys)
    guard named == described else {
      throw Self.changed(
        "the detail tokens and the table of fields name different fields: \(named.symmetricDifference(described).sorted().joined(separator: ", "))"
      )
    }
    var fields: [Field] = []
    for (list, takesContact) in [(lists[1], false), (lists[3], true)] {
      for name in list {
        guard let group = groupOfField[name], let types = typesOfGroup[group] else {
          throw Self.changed(
            "\(name)'s control group \"\(groupOfField[name] ?? "")\" is none of \(typesOfGroup.keys.sorted().joined(separator: ", "))"
          )
        }
        fields.append(Field(name: name, takesContact: takesContact, inputTypes: types))
      }
    }
    self.fields = fields
  }

  private static func changed(_ what: String) -> SpecError {
    SpecError(
      description:
        "spec: form-control-infrastructure.html: \(what): the page changed shape; read what it says now in Sources/generate/Autofill.swift"
    )
  }

  /// The four lists of the tokens: shipping and billing, the fields that take no contact, the contacts, and the fields
  /// that take one.
  private static func detailTokens(in page: String) throws -> [[String]] {
    guard let start = page.range(of: "id=autofill-detail-tokens>"),
      let end = page.range(
        of: "id=attr-fe-autocomplete-webauthn>", range: start.upperBound..<page.endIndex)
    else {
      throw changed("it has no \"autofill detail tokens\" that end with \"webauthn\"")
    }
    let lists = try page[start.upperBound..<end.lowerBound]
      .components(separatedBy: "<ul class=brief>").dropFirst().map { list in
        try list.components(separatedBy: "</ul>")[0].components(separatedBy: "<li>").dropFirst()
          .map { item in
            let cell = Cell(html: item)
            guard let token = cell.codes.first, cell.text.hasPrefix("\"\(token)\"") else {
              throw changed("the item \"\(cell.text)\" of the detail tokens begins with no token")
            }
            return token
          }
      }
    guard lists.count == 4 else {
      throw changed("the detail tokens have \(lists.count) lists of tokens, where 4 are read")
    }
    return lists
  }

  /// The table's fifth column by its first, which is one cell or, under a broader field, one after an empty cell.
  private static func controlGroups(in page: String) throws -> [String: String] {
    guard let start = page.range(of: "id=inappropriate-for-the-control>") else {
      throw changed("it says of no field that it is \"inappropriate for a control\"")
    }
    var groups: [String: String] = [:]
    for row in try bodyRows(of: page[start.upperBound...], named: "autofill fields") {
      let first = row.first { !$0.text.isEmpty }
      guard let first, let field = first.codes.first, first.text == "\"\(field)\"",
        let group = row.last?.text, row.count >= 4
      else {
        throw changed(
          "the row \"\(row.map(\.text).joined(separator: " | "))\" of the table of fields names no field first"
        )
      }
      guard groups.updateValue(group, forKey: field) == nil else {
        throw changed("the table of fields has two rows of \(field)")
      }
    }
    return groups
  }

  /// The `input` types of each control group. Each group holds `select` and `textarea` too, so that no field is
  /// inappropriate for one.
  private static func inputTypes(
    in page: String, keywordOfState: [String: String]
  ) throws -> [String: [String]] {
    guard let start = page.range(of: "The groups correspond to controls as follows:"),
      let end = page.range(of: "</dl>", range: start.upperBound..<page.endIndex)
    else {
      throw changed("it does not say which controls a group holds")
    }
    var groups: [String: [String]] = [:]
    for part in page[start.upperBound..<end.lowerBound].components(separatedBy: "<dt>").dropFirst()
    {
      let texts = part.components(separatedBy: "<dd>").map { Cell(html: $0).text }
      var others: Set<String> = []
      var types: [String] = []
      for control in texts.dropFirst() {
        if let state = control.wholeMatch(
          of: /input elements with a type attribute in the (.+) state/)
        {
          guard let keyword = keywordOfState[String(state.1)] else {
            throw changed("the group \(texts[0]) has the state \(state.1), which input.html lacks")
          }
          types.append(keyword)
        } else {
          others.insert(control)
        }
      }
      guard others == ["textarea elements", "select elements"] else {
        throw changed(
          "the group \(texts[0]) holds, beside inputs, \(others.sorted().joined(separator: ", ")), where a textarea and a select are in each"
        )
      }
      groups[texts[0]] = types
    }
    return groups
  }

  /// input.html's keyword table: the keyword of each state's name (`Telephone`'s is `tel`).
  private static func inputStates(in page: String) throws -> [String: String] {
    guard let table = page.range(of: "id=attr-input-type-keywords") else {
      throw SpecError(description: "spec: input.html has no table with id attr-input-type-keywords")
    }
    let rows = try bodyRows(of: page[table.upperBound...], named: "attr-input-type-keywords")
    return Dictionary(
      rows.filter { $0.count >= 2 }.map { ($0[1].text, $0[0].text) }, uniquingKeysWith: { $1 })
  }

  var source: String {
    var out = "// Code generated by swift run generate. DO NOT EDIT.\n"
    out +=
      "// From spec/form-control-infrastructure.html (WHATWG HTML, CC BY 4.0), \"Autofilling form controls\", and\n"
    out += "// spec/input.html; DESIGN.md decision 70.\n"
    for (name, keywords) in [
      ("AutofillField", fields.map(\.name)), ("AutofillAddress", addresses),
      ("AutofillContact", contacts),
    ] {
      out += keywordEnumSource(
        name: name, keywords: keywords, cases: keywords.map { caseName($0, in: name) })
    }
    out +=
      "\n// Decision 45: a field written where the Autocomplete that holds it stands.\nextension Autocomplete {\n"
    out += fields.map { field in
      let name = identifier(caseName(field.name, in: "AutofillField"))
      return
        "  @available(*, unavailable, message: \"an autofill field stands in .field: write .field(.\(name))\")\n"
        + "  public static var \(name): Autocomplete { fatalError(\"unavailable\") }\n"
    }.joined(separator: "\n")
    out += "}\n\nextension AutofillField {\n"
    out += "  /// Whether an `AutofillContact` may stand before it.\n"
    out += "  var takesContact: Bool {\n    switch self {\n"
    out += "    case \(cases(fields.filter(\.takesContact))): true\n"
    out += "    default: false\n    }\n  }\n"
    out += "\n  /// The types of `Input` it is appropriate for.\n"
    out += "  var inputTypes: [InputType] {\n    switch self {\n"
    var written: [[String]] = []
    for types in fields.map(\.inputTypes) where !written.contains(types) {
      written.append(types)
      let names = types.map { "." + caseName($0, in: "InputType") }.joined(separator: ", ")
      out += "    case \(cases(fields.filter { $0.inputTypes == types })): [\(names)]\n"
    }
    out += "    }\n  }\n}\n\nextension InputType {\n"
    out += "  /// Whether any `AutofillField` is appropriate for it.\n"
    out += "  var takesAnAutofillField: Bool {\n    switch self {\n"
    var taken: [String] = []
    for type in fields.flatMap(\.inputTypes) where !taken.contains(type) { taken.append(type) }
    let names = taken.map { "." + caseName($0, in: "InputType") }.joined(separator: ", ")
    return out + "    case \(names): true\n    default: false\n    }\n  }\n}\n"
  }

  private func cases(_ fields: [Field]) -> String {
    fields.map { "." + caseName($0.name, in: "AutofillField") }.joined(separator: ", ")
  }
}
