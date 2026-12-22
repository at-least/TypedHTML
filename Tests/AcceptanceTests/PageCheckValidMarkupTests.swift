import Testing
@_spi(Raw) import TypedHTML

// Decision 36, beside the refusals that still hold.

private func lines(_ node: any Node) -> [String] {
  node.check().map(\.withValue)
}

private func document(_ body: [any Flow]) -> Document {
  Document(lang: "en", head: Head(title: "Jobs"), body: Body(children: body))
}

private func missing(_ id: String, _ attribute: String = "for", path: String = "body > label")
  -> String
{
  "Pages/Jobs.swift:42: \(path): \(attribute) names id \"\(id)\", which no element has: give the element it means that id, or drop the reference"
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

@Test func aLinkToTheTopOrToAPercentEncodedIDPasses() {
  let page = document([
    A(href: "#TOP", children: ["Top"]), A(href: "#Top", children: ["Top"]),
    H2(id: "café", children: []), A(href: "#caf%C3%A9", children: ["Café"]),
  ])
  #expect(lines(page) == [])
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

/// A list's item is a listitem, though one under a `ul` of another role is not.
@Test func anItemsPlaceInItsSetIsTaken() {
  let list = Ul(items: [Li(aria: ARIA(level: 1, posinset: 1, setsize: 3), children: ["One"])])
  #expect(lines(list) == [])
}

/// A `td` is a gridcell in a table of role grid or treegrid, and a cell in another.
@Test func aGridsCellTakesWhatAGridcellDoes() {
  let grid = Table(
    role: .grid,
    rows: .rows([
      Tr(cells: [Td(aria: ARIA(expanded: false, selected: true), children: ["May"])])
    ]))
  #expect(lines(grid) == [])
}

/// ARIA in HTML says of a section's `generic` that it "SHOULD NOT be used", which allows it.
@Test func aSectionOfRoleGenericIsTaken() {
  #expect(lines(Section(role: .generic, children: [])) == [])
}
