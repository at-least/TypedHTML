import Testing
@_spi(Raw) import TypedHTML

// Decision 36, beside the refusals that still hold.

private func lines(_ node: any Node) -> [String] {
  node.check().map(\.withValue)
}

private func document(_ body: [any Flow]) -> Document {
  Document(lang: "en", head: Head(title: "Jobs"), body: Body(children: body))
}

private func missing(_ id: String, path: String) -> String {
  "Pages/Jobs.swift:42: \(path): for names id \"\(id)\", which no element has: give the element it means that id, or drop the reference"
}

@Test func anIDRawWritesIsOneAReferenceFinds() {
  let page = document([
    Raw(
      reason: "a vendor's form",
      html:
        #"<div id=one><input id='two'><span ID="three"></span><p class=x id = "a&amp;b&#x21;"></p></div>"#
    ),
    Label(for: "one", children: []), Label(for: "two", children: []),
    Label(for: "three", children: []),
    Label(for: "a&b!", children: []),
  ])
  #expect(lines(page) == [])
}

/// parsing.html: an "&" that starts no reference is itself, and a numeric reference is of digits alone.
@Test func anIDRawWritesWithAnAmpersandThatStartsNoReferenceIsFound() {
  let page = document([
    Raw(
      reason: "a vendor's form",
      html: #"<div id="a&&amp;b"></div><div id="c&d;&#33;"></div><div id="&#+65;&#x+41;"></div>"#),
    Label(for: "a&&b", children: []), Label(for: "c&d;!", children: []),
    Label(for: "&#+65;&#x+41;", children: []),
  ])
  #expect(lines(page) == [])
}

/// parsing.html, the RCDATA and RAWTEXT end tag name states: a name that only starts with the element's ends nothing.
@Test func anIDInTheTextOfARawTextElementAfterALongerEndTagIsNotOne() {
  let page = document([
    Div(id: "sample", children: []),
    Raw(
      reason: "a vendor's example",
      html:
        #"<textarea>a </textarea-end> <i id="sample"></i></TextArea ><script>'</scripts><i id="sample">'</script/><b id="after"></b>"#
    ),
    Label(for: "after", children: []),
  ])
  #expect(lines(page) == [])
}

/// parsing.html reads a character reference by code point, whatever stands beside it: U+0600 before its "&" and U+0301
/// after its ";" each join it to one Character.
@Test func anIDInRawWhoseReferenceTouchesACombiningScalarIsRead() {
  let page = document([
    Raw(
      reason: "a vendor's widget",
      html: "<i id=\"\u{600}&amp;a\"></i><i id=\"b&amp;\u{301}\"></i>"),
    P(children: [
      Label(for: "\u{600}&a", children: ["A"]), Label(for: "b&\u{301}", children: ["B"]),
    ]),
  ])
  #expect(lines(page) == [])
}

/// From 64 kB, as a walk by scalar that takes the square of the id spends most of a shorter one's time on what grows as
/// the id does.
@Test func aLongIDOfAmpersandsInRawIsReadInOneWalk() {
  func ampersands(_ bytes: Int) -> String { String(repeating: "&a", count: bytes / 2) }
  var refusals = 0
  let growth = Growth(from: 1 << 16, of: ampersands) {
    refusals += Raw(reason: "a vendor's widget", html: "<i id=\"\($0)\"></i>").check().count
  }
  #expect(refusals == 0)
  #expect(growth.isLinear, "\(growth)")
}

@Test func anIDInRawsCommentScriptOrTemplateIsNotOne() {
  let page = document([
    Raw(
      reason: "a vendor's widget",
      html: #"<!-- <i id="four"> --><script>let s = '<b id="five">'</script>"#
        + #"<template><em id="six"></em></template><div data-id="seven" title='id="eight"'></div>"#),
    P(children: [
      Label(for: "four", children: [], fileID: "Pages/Jobs.swift", line: 42),
      Label(for: "five", children: [], fileID: "Pages/Jobs.swift", line: 42),
      Label(for: "six", children: [], fileID: "Pages/Jobs.swift", line: 42),
      Label(for: "seven", children: [], fileID: "Pages/Jobs.swift", line: 42),
      Label(for: "eight", children: [], fileID: "Pages/Jobs.swift", line: 42),
    ]),
  ])
  #expect(
    lines(page)
      == ["four", "five", "six", "seven", "eight"].enumerated().map {
        missing($1, path: "body > p > label:nth-of-type(\($0 + 1))")
      })
}

@Test func anIDBothRawAndATypedElementWriteIsRefused() {
  let page = document([
    P(id: "total", children: []),
    Raw(
      reason: "a vendor's badge", html: #"<span id="total">3</span>"#, fileID: "Pages/Jobs.swift",
      line: 42),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > Raw: id \"total\" written twice: give each element an id of its own, or build it from what makes the element unique"
    ])
}

@Test func anIDRawWritesTwiceIsRefused() {
  let page = Div(children: [
    Raw(
      reason: "a vendor's list", html: #"<li id=row></li><li id=row></li>"#,
      fileID: "Pages/Jobs.swift", line: 42)
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: div > Raw: id \"row\" written twice: give each element an id of its own, or build it from what makes the element unique"
    ])
}

@Test func aHiddenInputInALabelIsNotItsControl() {
  let page = Label(children: [
    Input(name: "token", type: .hidden), "Email", Input(name: "email", type: .email),
  ])
  #expect(lines(page) == [])
}

@Test func aHiddenInputInALabelForAnotherControlPasses() {
  let page = Div(children: [
    Label(for: "email", children: [Input(name: "token", type: .hidden), "Email"]),
    Input(name: "email", type: .email, id: "email"),
  ])
  #expect(lines(page) == [])
}

@Test func ariaHiddenOnWhatTakesNoFocusPasses() {
  let hidden = ARIA(hidden: true)
  let page = Div(children: [
    Div(contenteditable: .false, aria: hidden, children: []),
    Div(inert: true, children: [Button(aria: hidden, children: [])]),
    Div(hidden: true, children: [A(href: "/jobs", aria: hidden, children: [])]),
    Fieldset(disabled: true, children: [Input(name: "q", aria: hidden)]),
    // interaction.html: a focusable area "is not actually disabled", whatever its tabindex.
    Button(disabled: true, tabindex: -1, aria: hidden, children: []),
    Fieldset(disabled: true, children: [Button(tabindex: 0, aria: hidden, children: [])]),
    Fieldset(disabled: true, tabindex: 0, aria: hidden, children: []),
    Fieldset(disabled: true, children: [Fieldset(tabindex: 0, aria: hidden, children: [])]),
    Select(options: [
      Option(disabled: true, tabindex: 0, aria: hidden, text: "a"),
      Optgroup(
        disabled: true, label: "b", options: [Option(tabindex: 0, aria: hidden, text: "c")]),
    ]),
    Fieldset(
      disabled: true,
      children: [Select(options: [Option(tabindex: 0, aria: hidden, text: "d")])]),
    Img(
      alt: .text("Floor plan"), src: "/plan.png", aria: hidden,
      attributes: [Attribute(name: "usemap", value: "#rooms")]),
  ])
  #expect(lines(page) == [])
}

@Test func ariaHiddenInADisabledFieldsetsLegendIsRefused() {
  let page = Fieldset(
    disabled: true,
    legend: Legend(children: [
      Input(
        name: "all", type: .checkbox, aria: ARIA(hidden: true), fileID: "Pages/Jobs.swift", line: 42
      )
    ]),
    children: [])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: fieldset > legend > input: aria-hidden=\"true\" on a focusable <input>: drop it, or take the element out of the focus order"
    ])
}

@Test func ariaHiddenOnAnOptionThatTakesFocusIsRefused() {
  let page = Select(options: [
    Option(
      tabindex: 0, aria: ARIA(hidden: true), text: "a", fileID: "Pages/Jobs.swift", line: 42)
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: select > option: aria-hidden=\"true\" on a focusable <option>: drop it, or take the element out of the focus order"
    ])
}

@Test func aLinkToTheTopOrToAPercentEncodedIDPasses() {
  let page = document([
    A(href: "#TOP", children: ["Top"]), A(href: "#Top", children: ["Top"]),
    H2(id: "café", children: []), A(href: "#caf%C3%A9", children: ["Café"]),
  ])
  #expect(lines(page) == [])
}

/// url.html's percent-decode reads two ASCII hex digits: a sign is none.
@Test func aLinkWhosePercentIsNoEncodedByteNamesTheIDAsItIsWritten() {
  let page = document([
    H2(id: "a\u{1}", children: []),
    A(href: "#a%+1", children: ["Go"], fileID: "Pages/Jobs.swift", line: 42),
    H2(id: "b%+1", children: []), A(href: "#b%+1", children: ["Go"]),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > a:nth-of-type(1): href \"#a%+1\" names an id no element has: give the element it means the id it names, percent-decoded, or link elsewhere"
    ])
}

@Test func aMediaHoldingOnlyNonASCIISpaceAroundAllPasses() {
  let page = Picture(
    sources: [
      ImageSource(srcset: "/a.avif", attributes: [Attribute(name: "media", value: "all\u{A0}")]),
      ImageSource(srcset: "/a.webp"),
    ],
    img: Img(alt: .text("Logo"), src: "/a.png"))
  #expect(lines(page) == [])
}

/// The rowspan above pushes the header to column 3, outside the group; counted from its own row it is in column 2.
@Test func aColumnGroupHeaderARowspanPushesOutOfItsGroupIsRefused() {
  let page = Table(
    colgroups: [Colgroup(cols: [Col(attributes: [Attribute(name: "span", value: "2")])])],
    rows: .rows([
      Tr(cells: [Td(rowspan: 2, children: []), Td(children: []), Td(children: [])]),
      Tr(cells: [
        Td(children: []),
        Th(scope: .colgroup, children: [], fileID: "Pages/Jobs.swift", line: 42),
      ]),
    ]))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: table > tr:nth-of-type(2) > th: <th scope=colgroup> outside a column group: give the table a Colgroup over its column, or give it scope: .col"
    ])
}

/// tables.html: a rowspan of 0 spans to the end of its row group, so the header two rows below is in column 2.
@Test func aRowspanOfZeroSpansTheRowGroup() {
  let page = Table(
    colgroups: [Colgroup(cols: [Col()])],
    rows: .rows([
      Tr(cells: [Td(rowspan: 0, children: []), Td(children: [])]),
      Tr(cells: [Td(children: [])]),
      Tr(cells: [Th(scope: .colgroup, children: [], fileID: "Pages/Jobs.swift", line: 42)]),
    ]))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: table > tr:nth-of-type(3) > th: <th scope=colgroup> outside a column group: give the table a Colgroup over its column, or give it scope: .col"
    ])
}

@Test func aColumnGroupHeaderBesideARowspanInItsGroupPasses() {
  let page = Table(
    colgroups: [Colgroup(cols: [Col(attributes: [Attribute(name: "span", value: "2")])])],
    rows: .rows([
      Tr(cells: [Td(rowspan: 2, children: []), Td(children: [])]),
      Tr(cells: [Th(scope: .colgroup, children: [])]),
    ]))
  #expect(lines(page) == [])
}

private func columnHeader(_ line: UInt) -> Th {
  Th(scope: .colgroup, children: [], fileID: "Pages/Jobs.swift", line: line)
}

/// Three columns in groups, and cells that end within them and past them, down and across: a header is refused where the
/// cells before it and above it leave it a column past the third.
@Test func columnGroupHeadersAmongSpansPastTheirGroupsAndWithinAreToldApart() {
  let page = Table(
    colgroups: [Colgroup(cols: [spanning("2"), Col()])],
    rows: .rows([
      Tr(cells: [
        Td(rowspan: 2, children: []), Td(colspan: 2, rowspan: 3, children: []), columnHeader(10),
      ]),
      Tr(cells: [columnHeader(11)]),
      Tr(cells: [columnHeader(12), columnHeader(13)]),
      Tr(cells: [Td(colspan: 2, children: []), columnHeader(14), columnHeader(15)]),
      Tr(cells: [
        Td(colspan: 2, children: []), Td(colspan: 5, rowspan: 2, children: []), columnHeader(16),
      ]),
      Tr(cells: [columnHeader(17), columnHeader(18), columnHeader(19)]),
    ]))
  #expect(page.check().map(\.line) == [10, 11, 13, 15, 16, 19])
}

/// tables.html: a slot that two cells cover is covered by each. The cell of two columns runs over the second, which the
/// rowspan above it covers a row further, so the last row's second header is in column 3.
@Test func aColumnGroupHeaderBelowARowspanThatAColspanRunsOverIsPushedOutOfItsGroup() {
  let page = Table(
    colgroups: [Colgroup(cols: [spanning("2")])],
    rows: .rows([
      Tr(cells: [Td(children: []), Td(rowspan: 3, children: [])]),
      Tr(cells: [Td(colspan: 2, children: [])]),
      Tr(cells: [columnHeader(10), columnHeader(11)]),
    ]))
  #expect(page.check().map(\.line) == [11])
}

private func spanning(_ span: String) -> Col {
  Col(attributes: [Attribute(name: "span", value: span)])
}

/// tables.html: a col's span of 0 is 1.
@Test func aColumnGroupHeaderUnderAColOfSpanZeroPasses() {
  let page = Table(
    colgroups: [Colgroup(cols: [spanning("0"), spanning("0")])],
    rows: .rows([Tr(cells: [Th(children: []), Th(scope: .colgroup, children: [])])]))
  #expect(lines(page) == [])
}

/// common-microsyntaxes.html's rules for parsing non-negative integers: ASCII whitespace, at most one sign, then digits,
/// and whatever follows them. tables.html makes an error or a 0 a span of 1.
@Test(arguments: [
  ("2", 2), (" 2", 2), ("\t\n2", 2), ("+2", 2), (" +2", 2), ("2px", 2), ("2 3", 2),
  ("+ 2", 1), ("++2", 1), ("+-2", 1), ("-2", 1), ("-0", 1), ("-", 1), ("\u{A0}2", 1), ("two", 1),
  ("", 1),
])
func aColsSpanIsReadAsThePageReadsIt(span: String, columns: Int) {
  let grouped = (0..<4).filter { before in
    lines(
      Table(
        colgroups: [Colgroup(cols: [spanning(span)])],
        rows: .rows([
          Tr(
            cells: Array(repeating: Th(children: []), count: before)
              + [Th(scope: .colgroup, children: [])])
        ]))) == []
  }
  #expect(grouped == Array(0..<columns))
}

/// form-elements.html: a select's display size is read by the same rules.
@Test(arguments: [("2", true), (" +2", true), ("1", false), ("+ 2", false), ("-2", false)])
func aSelectsSizeIsReadAsThePageReadsIt(size: String, isListbox: Bool) {
  let select = Select(
    role: .listbox, aria: ARIA(label: "Size"),
    attributes: [Attribute(name: "size", value: size)], options: [])
  #expect((lines(select) == []) == isListbox)
}

/// tables.html: a col's span over 1000 is 1000, so spans as large as an Int add up without overflowing.
@Test(arguments: [["1001"], ["\(Int.max)"], ["\(Int.max)0"], ["500", "500"]])
func aColumnGroupHeaderPastAThousandColumnsOfAColIsRefused(spans: [String]) {
  let page = Table(
    colgroups: [Colgroup(cols: spans.map(spanning))],
    rows: .rows([
      Tr(cells: [
        Td(colspan: 1000, children: []),
        Th(scope: .colgroup, children: [], fileID: "Pages/Jobs.swift", line: 42),
      ])
    ]))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: table > tr > th: <th scope=colgroup> outside a column group: give the table a Colgroup over its column, or give it scope: .col"
    ])
}

@Test func colSpansWhoseSumIsPastAnIntAreCounted() {
  let page = Table(
    colgroups: [Colgroup(cols: [spanning("\(Int.max)"), spanning("1")])],
    rows: .rows([Tr(cells: [Th(scope: .colgroup, children: [])])]))
  #expect(lines(page) == [])
}

/// A list's item is a listitem, and one under a `ul` of another role is none. The check does not model the list's role,
/// so it takes there too what a listitem takes (decision 36).
@Test func anItemsPlaceInItsSetIsTaken() {
  for role in [nil, .tree] as [Role?] {
    let list = Ul(
      role: role,
      items: [Li(aria: ARIA(level: 1, posinset: 1, setsize: 3), children: ["One"])])
    #expect(lines(list) == [])
  }
}

/// A `td` is a gridcell in a table of role grid or treegrid, and a cell in another, where WAI-ARIA supports no
/// aria-selected. The check does not model the table's role, so it takes there too what a gridcell takes (decision 36).
@Test func aGridsCellTakesWhatAGridcellDoes() {
  for role in [.grid, nil] as [Role?] {
    let table = Table(
      role: role,
      rows: .rows([
        Tr(cells: [Td(aria: ARIA(expanded: false, selected: true), children: ["May"])])
      ]))
    #expect(lines(table) == [])
  }
}

/// ARIA in HTML says of a section's `generic` that it "SHOULD NOT be used", which allows it.
@Test func aSectionOfRoleGenericIsTaken() {
  #expect(lines(Section(role: .generic, children: [])) == [])
}

private struct Badge: Flow {
  func render(into writer: inout HTMLWriter) {}
}

/// Decision 42: a hidden input has no name and needs none, and html-aam-1.0.html names the others by their value, their
/// alt or the browser's own word, but for a button without a value, which has no name and is missed.
@Test(arguments: [InputType.hidden, .submit, .reset, .image, .button])
func anInputNamedByNoLabelPasses(type: InputType) {
  #expect(lines(document([Input(type: type)])) == [])
}

/// Each names its control by one of html-aam-1.0.html's steps.
@Test func aControlNamedAnyWayPasses() {
  let help: ID = "help"
  let controls: [any Phrasing] = [
    Input(aria: ARIA(label: "Email")),
    Select(aria: ARIA(labelledby: [help]), options: []),
    Textarea(title: "Notes", text: ""),
    Label(children: ["Email", Input()]),
    Label(children: [Img(alt: .text("Size"), src: "/i.png"), Select(options: [])]),
    Label(title: "Notes", children: [Textarea(text: "")]),
  ]
  let ranges: [Span] = [
    (.slider, ARIA(valuenow: "5")), (.slider, ARIA(valuetext: "five")),
    (.spinbutton, ARIA(valuetext: "5")),
  ].map { (role: Role, aria: ARIA) in Span(role: role, aria: aria, children: []) }
  for control in controls + ranges.map({ Label(children: [Input(), $0]) }) {
    #expect(lines(document([control, P(id: help, children: ["Help"])])) == [])
  }
  let byID = document([
    Label(for: "email", children: []), Label(for: "email", children: ["Email"]),
    Input(id: "email"),
  ])
  #expect(lines(byID) == [], "one label of two has words")
}

@Test(arguments: [InputType.text, .password, .number, .search, .tel, .email, .url])
func anInputNamedByItsPlaceholderPasses(type: InputType) {
  #expect(lines(document([Input(placeholder: "Email", type: type)])) == [])
}

@Test func aControlNamedByItsPlaceholderPasses() {
  #expect(lines(document([Input(placeholder: "Email")])) == [])
  #expect(lines(document([Textarea(placeholder: "Notes", text: "")])) == [])
  #expect(lines(document([Textarea(aria: ARIA(placeholder: "Notes"), text: "")])) == [])
}

/// accname-1.2.html reads the hidden text of a label that is hidden itself.
@Test func aControlWhoseLabelIsHiddenPasses() {
  let label = Label(for: "email", children: [Span(hidden: true, children: ["Email"])])
  let hidden = Div(hidden: true, children: [label])
  #expect(lines(document([hidden, Input(id: "email")])) == [])
  #expect(lines(document([hidden, Button(id: "email", children: [])])) == [])
}

@Test func aControlNotRenderedAtLoadPasses() {
  let page = document([
    Dialog(children: [Input()]), Div(hidden: true, children: [Select(options: [])]),
    Template(children: [Label(children: [Textarea(text: "")])]),
  ])
  #expect(lines(page) == [])
}

/// The page around the fragment may hold a label for the id, or the label the fragment is put into.
@Test func aControlOfAFragmentWhoseLabelMayStandOutsideItPasses() {
  #expect(lines(Div(children: [Input(id: "email")])) == [])
  #expect(lines(Div(children: [Input()])) == [])
  #expect(lines(Label(children: [Input(id: "email")])) == [])
  #expect(
    lines(Div(children: [Label(for: "email", children: []), Input(id: "email")])) == [])
}

@Test func aControlWhoseLabelARawWritesPasses() {
  let labels = [
    "<label for=a&amp;b>Email</label>", #"<LABEL class="x" FOR='a&#38;b' for=c>Email</LABEL>"#,
  ]
  for html in labels {
    let page = document([Raw(reason: "a vendor's label", html: html), Input(id: "a&b")])
    #expect(lines(page) == [])
  }
  let button = document([
    Raw(reason: "a vendor's label", html: "<label for=save>Save</label>"),
    Button(id: "save", children: []),
  ])
  #expect(lines(button) == [])
}

@Test func aControlOrAButtonInALabelARawOpensPasses() {
  let named: [any Phrasing] = [Input(), Button(children: [])]
  for element in named {
    let page = document([
      Raw(reason: "a vendor's label", html: "<label>Email "), element,
      Raw(reason: "a vendor's label", html: "</label>"),
    ])
    #expect(lines(page) == [])
  }
}

@Test func aControlAfterALabelARawClosesIsRefused() {
  let page = document([
    Raw(reason: "a vendor's label", html: "<label>Email <input></label>"),
    Input(fileID: "Pages/Jobs.swift", line: 42),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > input: <input> with no accessible name: write a Label(for: …, children: [...]) whose for: is the <input>'s id: (give it one if it has none), or give the <input> aria: ARIA(label: …), or hidden: true where the page never shows it"
    ])
}

/// A label may hold what the check cannot read, or a node type of a site's own write the label.
@Test func aControlWhoseLabelTheCheckCannotReadPasses() {
  #expect(lines(Label(children: [Raw(reason: "a test", html: "Email"), Input()])) == [])
  #expect(lines(document([Badge(), Input(id: "email")])) == [])
  #expect(lines(document([Badge(), Button(id: "email", children: [])])) == [])
}

/// wai-aria-1.2.html requires no name of a menu, the one such role ARIA in HTML allows on a control.
@Test func aSelectOfRoleMenuPassesWithNoName() {
  #expect(lines(document([Select(role: .menu, options: [])])) == [])
}
