import Foundation
import Testing

@testable import generate

// Each page the generator reads, changed or cut to the shape it cannot read: it stops, naming the page and what to
// correct, where it would otherwise write a library that judges nothing or misjudges.

@Test(arguments: [
  ("<p>no table</p>", #"spec: no table captioned "List of elements""#),
  (
    "<table><caption>List of elements</caption><tr><td>a</table>",
    #"spec: table "List of elements" has no tbody"#
  ),
])
func aListTableThatCannotBeFoundStopsTheGenerator(page: String, want: String) {
  let error = #expect(throws: SpecError.self) {
    try tableRows(captioned: "List of elements", in: page)
  }
  #expect(error?.description == want)
}

@Test func anInputPageWithoutItsTypeTableStopsTheGenerator() {
  let error = #expect(throws: SpecError.self) { try inputTypeKeywords(in: "<p>input</p>") }
  #expect(error?.description == "spec: input.html has no table with id attr-input-type-keywords")
}

@Test func aGroupingPageWithoutOlStatesStopsTheGenerator() {
  let error = #expect(throws: SpecError.self) { try olTypeStates(in: "<p>ol</p>") }
  #expect(error?.description == "spec: grouping-content.html has no ids attr-ol-type-keyword-")
}

private func ariaPage(property: String, value: String?) -> String {
  let row = value.map {
    #"<tr><th class="property-value-head" scope="row">Value:</th><td>\#($0)</td></tr>"#
  }
  return #"<section class="property" id="\#(property)"><table>\#(row ?? "")</table></section>"#
}

@Test(arguments: [
  (
    ariaPage(property: "aria-label", value: nil),
    "spec: wai-aria-1.2.html: aria-label has no Value row"
  ),
  (
    ariaPage(property: "aria-label", value: "colour"),
    #"spec: wai-aria-1.2.html: aria-label's value type "colour""#
  ),
  (
    ariaPage(property: "aria-busy", value: "true/false"),
    "spec: wai-aria-1.2.html: no aria-label section"
  ),
])
func anARIAPropertyThatCannotBeReadStopsTheGenerator(page: String, want: String) {
  let error = #expect(throws: SpecError.self) { try ariaProperties(in: page) }
  #expect(error?.description == want)
}

@Test func aWAIARIAPageWithoutRoleSectionsStopsTheGenerator() {
  let error = #expect(throws: SpecError.self) {
    try ariaRoles(in: #"<section class="role" id="button"></section>"#)
  }
  #expect(error?.description == "spec: wai-aria-1.2.html: no role sections")
}

@Test(arguments: [
  (
    "<table><tr><th id=\"el-div\">div<td>generic</table>", "spec: html-aria.html has no rules table"
  ),
  (
    "Rules of ARIA attribute usage by HTML element<table><tr><th id=\"el-div\">div<td>generic<td>Any role<td>more</table>",
    "spec: html-aria.html: row el-div has 3 cells"
  ),
])
func anARIAInHTMLTableThatCannotBeReadStopsTheGenerator(page: String, want: String) {
  let error = #expect(throws: SpecError.self) {
    try htmlARIATableRows(in: page, elements: ["div"], inputTypes: [])
  }
  #expect(error?.description == want)
}

@Test func anElementOfNoARIAInHTMLRowStopsTheGenerator() {
  let error = #expect(throws: SpecError.self) { try ariaAllowance(for: "div", rows: []) }
  #expect(error?.description == "spec: html-aria.html has no row for div")
}

private func categoriesPage(interactiveExceptions exceptions: String) -> String {
  "<table><caption>List of element content categories</caption><tbody>"
    + "<tr><td>Interactive content<td><code>button</code><td>\(exceptions)</table>"
}

@Test(arguments: [
  (
    "<table><caption>List of element content categories</caption><tbody></table>",
    "spec: indices.html's categories table has no Interactive content"
  ),
  (
    categoriesPage(interactiveExceptions: "img"),
    #"spec: indices.html: interactive "img" has no condition"#
  ),
  (
    categoriesPage(interactiveExceptions: "img (if the alt attribute is present)"),
    #"spec: indices.html: interactive img's condition "if the alt attribute is present" is not read"#
  ),
])
func aCategoriesTableThePageCheckCannotReadStopsTheGenerator(indices: String, want: String) {
  let error = #expect(throws: SpecError.self) {
    try CheckTablesEmitter(indices: indices, waiARIA: "", htmlARIARows: [])
  }
  #expect(error?.description == want)
}

@Test(arguments: [
  (
    #"<section class="role" id="generic"><td class="role-disallowed"></td></section>"#,
    "spec: wai-aria-1.2.html: generic prohibits no aria-label"
  ),
  (
    #"<section class="role" id="generic"><td class="role-disallowed"><code>aria-label</code></td></section>"#,
    "spec: wai-aria-1.2.html: roletype supports no aria-hidden"
  ),
])
func aRoleTableThePageCheckReliesOnMissingStopsTheGenerator(waiARIA: String, want: String) throws {
  let indices = try Inputs(root: packageRoot).indices
  let error = #expect(throws: SpecError.self) {
    try CheckTablesEmitter(indices: indices, waiARIA: waiARIA, htmlARIARows: [])
  }
  #expect(error?.description == want)
}

@Test func aRequiredParameterOfATypeWithNoPhraseStopsTheGenerator() {
  let error = #expect(throws: SpecError.self) {
    try requiredRefusals(of: "Box", parameters: ["shape: Shape"])
  }
  #expect(
    error?.description == "no phrase for Shape: add how one is written to Refusals.swift's phrases")
}

/// An `el-input-` row of no input type keys nothing, so the page check would read no rule for it.
@Test func anARIAInHTMLInputRowOfNoTypeStopsTheGenerator() {
  let error = #expect(throws: SpecError.self) {
    try htmlARIARowKey("el-input-colour", elements: ["input"], inputTypes: ["color"])
  }
  #expect(
    error?.description
      == "spec: html-aria.html: row el-input-colour is no element of indices.html, no input type and no row of htmlARIAVariantRows or htmlARIANotWalkedRows: key it in Sources/generate/ARIA.swift"
  )
}

@Test func aCellsTextIsItsWordsWithEntitiesDecoded() {
  let cell = Cell(html: "<a href=x>Tom &amp; Jerry</a>\n  &lt;b&gt; &quot;q&quot; &amp;lt;")
  #expect(cell.text == #"Tom & Jerry <b> "q" &lt;"#)
}

/// Each keyword once, in the table's order, though the table names each more than once.
@Test func theInputTypesAreTheKeywordTablesKeywords() throws {
  let page =
    "<table id=attr-input-type-keywords><tr><td><a href=#attr-input-type-text-keyword>text</a>"
    + "<a href=#attr-input-type-text-keyword>text</a><tr><td><a href=#attr-input-type-search-keyword>"
    + "search</a></table><a href=#attr-input-type-week-keyword>week</a>"
  #expect(try inputTypeKeywords(in: page) == ["text", "search"])
}

/// A section whose own tag has no id is no property, though an element inside it has one.
@Test func aSectionWithoutItsOwnIdIsNoProperty() throws {
  let page =
    #"<section class="property"><p id="aria-x">x</p></section>"#
    + #"<section class="property" id="aria-label"><table><tr><th class="property-value-head" scope="row">Value:</th><td>string</td></tr></table></section>"#
  #expect(try ariaProperties(in: page).map(\.name) == ["aria-label"])
}

/// Whether a row of html-aria.html allows a role at all, by the words that open its list.
@Test(arguments: [
  ("Any role", true),
  ("Roles: button or link.", true),
  ("Role: alertdialog. Global aria-* attributes.", true),
  (
    "The following roles are allowed, but are NOT RECOMMENDED: button. Global aria-* attributes.",
    true
  ),
  ("No role Naming Prohibited Otherwise, global aria-* attributes.", false),
])
func anARIAInHTMLRowAllowsARoleWhenItListsOne(rules: String, want: Bool) {
  let row = HTMLARIATableRow(id: "el-x", key: .elements(["x"]), implicitRole: "", rules: rules)
  #expect(row.allowance.allowsRole == want)
}

@Test func anElementsTableRowOfFewerCellsStopsTheGenerator() {
  let page =
    "<table><caption>List of elements</caption><tbody><tr><th><code>p</code><td>Paragraph</table>"
  let error = #expect(throws: SpecError.self) { try elementTableRows(in: page) }
  #expect(
    error?.description
      == #"spec: indices.html: the List of elements row "p" has 2 cells, where 6 are read: the page changed shape; read its new columns in Sources/generate/Spec.swift"#
  )
}

@Test(arguments: ["button", "input-text"])
func anARIAInHTMLRowIdWithoutElStopsTheGenerator(id: String) {
  let error = #expect(throws: SpecError.self) {
    try htmlARIARowKey(id, elements: ["button", "input"], inputTypes: ["text"])
  }
  #expect(
    error?.description
      == "spec: html-aria.html: row \(id) has no el- prefix, where an id is el- and an element or input type (el-\(id)) or a row of htmlARIAVariantRows or htmlARIANotWalkedRows: key it in Sources/generate/ARIA.swift"
  )
}

/// Decision 55: a keyword the enum misspells or lacks stops the generator, as does one the page gains.
@Test(arguments: [
  (
    "case .showModal: \"show-modal\"", "case .showModal: \"show-modals\"",
    #""show-modals", "#
  ),
  ("    case .showModal: \"show-modal\"\n", "", ""),
])
func aButtonCommandThatIsNotThePagesStopsTheGenerator(
  written: String, changed: String, keywords: String
) throws {
  var inputs = try Inputs(root: packageRoot)
  let file = try #require(inputs.librarySources.firstIndex { $0.contains(written) })
  inputs.librarySources[file].replace(written, with: changed)
  let error = #expect(throws: SpecError.self) { try generate(inputs) }
  #expect(
    error?.description
      == #"spec: indices.html's command keywords are ["close", "hide-popover", "request-close", "show-modal", "show-popover", "toggle-popover"], where Sources/TypedHTML/ButtonCommand.swift writes ["close", "hide-popover", "request-close", \#(keywords)"show-popover", "toggle-popover"]: give the enum a case for each, written as the page has it"#
  )
}

/// A name with a capital is looked up by its key, which can stand for one name alone (decision 28).
@Test func twoNamesOfOneKeyStopTheGenerator() throws {
  let error = #expect(throws: SpecError.self) {
    try byKey(["xml:lang", "id", "xml-lang", "id"], of: "attributes")
  }
  #expect(
    error?.description
      == "spec: xml-lang and xml:lang, both attributes, are one name without their \"-\", \":\" and capitals, xmllang: look at how attributeNameRefusal (Sources/AttributeRules/AttributeRules.swift) is to tell them apart"
  )
  let names = try byKey(["xml:lang", "id", "id"], of: "attributes")
  #expect(names.map(\.key) == ["id", "xmllang"])
  #expect(names.map(\.value) == ["id", "xml:lang"])
}

@Test func htmxsNamesAreReadFromItsReference() throws {
  let row = { (path: String, name: String) in
    #"<a href="https://htmx.org/\#(path)"><code>\#(name)</code></a>"#
  }
  let get = row("attributes/hx-get/", "hx-get")
  let load = row("events/#htmx:load", "htmx:load")
  let names = try htmxNames(
    in: get + row("attributes/hx-on/", "hx-on*") + row("attributes/hx-partial/", "hx-partial")
      + load)
  #expect(names.attributes == ["hx-get"])
  #expect(names.events == ["load"])
  for (page, what) in [(load, "no attribute"), (get, "no event")] {
    let error = #expect(throws: SpecError.self) { try htmxNames(in: page) }
    let text = error?.description ?? ""
    #expect(text.hasPrefix("spec: htmx/reference.html names \(what) where it did"), "\(text)")
  }
}

/// Decision 70. The committed page with one text of it changed, all of its places or the first alone.
@Test(arguments: [
  (
    "id=autofill-detail-tokens>", "id=tokens>",
    "it has no \"autofill detail tokens\" that end with \"webauthn\""
  ),
  (
    "<ul class=brief>", "<ul>", "the detail tokens have 0 lists of tokens, where 4 are read"
  ),
  (
    "id=inappropriate-for-the-control>", "id=inappropriate>",
    "it says of no field that it is \"inappropriate for a control\""
  ),
  (
    "data-dfn-type=attr-value><code>postal-code</code>",
    "data-dfn-type=attr-value><code>zip</code>",
    "the detail tokens and the table of fields name different fields: postal-code, zip"
  ),
  (
    "The groups correspond to controls as follows:", "The groups:",
    "it does not say which controls a group holds"
  ),
  (
    "<dfn id=control-group-month>Month</dfn>", "<dfn id=control-group-month>Months</dfn>",
    "cc-exp's control group \"Month\" is none of Date, Months, Multiline, Numeric, Password, Tel, Text, URL, Username"
  ),
  (
    "data-dfn-type=attr-value><code>given-name</code>",
    "data-dfn-type=attr-value><code>family-name</code>",
    "the table of fields has two rows of family-name"
  ),
  (
    "\"<code id=autofilling-form-controls:-the-autocomplete-attribute:attr-fe-autocomplete-nickname>",
    "<code>", "the item \"nickname\"\" of the detail tokens begins with no token"
  ),
  (
    ">\"<dfn data-dfn-for=button/autocomplete,fieldset/autocomplete,input/autocomplete,object/autocomplete,output/autocomplete,select/autocomplete,textarea/autocomplete id=attr-fe-autocomplete-impp ",
    ">or \"<dfn id=impp ",
    "the row \"or \"impp\" | URL representing an instant messaging protocol endpoint (for example, \"aim:goim?screenname=example\" or \"xmpp:fred@example.net\") | Valid URL string | irc://example.org/timbl,isuser | URL\" of the table of fields names no field first"
  ),
  (
    ">Telephone</a>", ">Phone</a>", "the group Tel has the state Phone, which input.html lacks"
  ),
])
func anAutofillPageOfAnotherShapeStopsTheGenerator(old: String, new: String, what: String) throws {
  let inputs = try Inputs(root: packageRoot)
  #expect(inputs.formControls.contains(old), "the committed page has no \(old) to change")
  let page = inputs.formControls.replacing(old, with: new)
  let error = #expect(throws: SpecError.self) {
    try Autofill(formControls: page, input: inputs.input)
  }
  #expect(
    error?.description
      == "spec: form-control-infrastructure.html: \(what): the page changed shape; read what it says now in Sources/generate/Autofill.swift"
  )
}

@Test func anAutofillGroupWithoutASelectStopsTheGenerator() throws {
  let inputs = try Inputs(root: packageRoot)
  let page = inputs.formControls.replacing(#/<a [^>]*>select</a></code> elements/#, with: "menus")
  let error = #expect(throws: SpecError.self) {
    try Autofill(formControls: page, input: inputs.input)
  }
  #expect(
    error?.description.contains(
      "the group Text holds, beside inputs, menus, textarea elements, where a textarea and a select are in each"
    ) == true, "got \(error?.description ?? "none")")
}

/// The keywords of the types that the page has each field for, without the generator's reading: the page is text with no
/// tag in it, a row or a group a line, and the keyword of a state is written out here.
private func fieldsByTheTestsOwnReading(of page: String) throws -> [String: [String]] {
  let keywords = [
    "Hidden": "hidden", "Text": "text", "Search": "search", "Telephone": "tel", "URL": "url",
    "Email": "email", "Password": "password", "Date": "date", "Month": "month", "Number": "number",
  ]
  let lines = { (from: String, to: String, mark: String) in
    let start = try #require(page.range(of: from)).upperBound
    let end = try #require(page.range(of: to, range: start..<page.endIndex)).lowerBound
    return page[start..<end].components(separatedBy: mark).dropFirst().map {
      $0.replacing(#/<td[^>]*>/#, with: "\t").replacing(#/<[^>]*>/#, with: "")
        .replacing(#/ *\n */#, with: " ").trimmingCharacters(in: .whitespaces)
    }
  }
  var types: [String: [String]] = [:]
  for group in try lines("The groups correspond to controls as follows:", "</dl>", "<dt>") {
    let name = try #require(group.prefixMatch(of: #/[A-Z][A-Za-z]*/#))
    types[String(name.output)] = try group.matches(of: #/in the ([A-Za-z-]+) state/#).map {
      try #require(keywords[String($0.output.1)], "\($0.output.1)")
    }
  }
  var fields: [String: [String]] = [:]
  for row in try lines("id=inappropriate-for-the-control>", "</table>", "<tr>") {
    guard let name = row.firstMatch(of: #/"([a-z0-9-]+)"/#)?.output.1 else { continue }
    let group = try #require(row.split(separator: "\t").last).trimmingCharacters(in: .whitespaces)
    let taking: [String] = try #require(types[group], "\(name): \(group)")
    fields[String(name)] = taking
  }
  return fields
}

@Test func theAutofillFieldsAreReadWithTheirContactAndTheirInputTypes() throws {
  let inputs = try Inputs(root: packageRoot)
  let autofill = try Autofill(formControls: inputs.formControls, input: inputs.input)
  #expect(autofill.addresses == ["shipping", "billing"])
  #expect(autofill.contacts == ["home", "work", "mobile", "fax", "pager"])
  let want = try fieldsByTheTestsOwnReading(of: inputs.formControls)
  #expect(want.count == 54)
  #expect(autofill.fields.map(\.name).sorted() == want.keys.sorted())
  #expect(
    autofill.fields.filter(\.takesContact).map(\.name) == [
      "tel", "tel-country-code", "tel-national", "tel-area-code", "tel-local", "tel-local-prefix",
      "tel-local-suffix", "tel-extension", "email", "impp",
    ])
  for field in autofill.fields {
    #expect(field.inputTypes == want[field.name], "\(field.name)")
  }
}
