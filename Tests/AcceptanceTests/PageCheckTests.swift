import Testing
@_spi(Raw) import TypedHTML

// Decision 33.

private func lines(_ node: any Node) -> [String] {
  node.check().map(\.withValue)
}

private func document(head: [any Metadata] = [], _ body: [any Flow]) -> Document {
  Document(lang: "en", head: Head(title: "Jobs", children: head), body: Body(children: body))
}

@Test func aLinkInsideALinkIsRefused() {
  let page = A(
    href: "/jobs",
    children: [A(href: "/job", children: ["Job"], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == ["Pages/Jobs.swift:42: a > a: <a> inside <a>: move the <a> out of the <a>"])
}

@Test func interactiveContentInsideALinkIsRefused() {
  let page = A(
    href: "/jobs", children: [Button(children: ["Apply"], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: a > button: interactive content inside <a>: move the <button> out of the <a>"
    ])
}

@Test func anElementWithTabindexInsideALinkIsRefused() {
  let page = A(
    href: "/jobs",
    children: [Span(tabindex: 0, children: ["Jobs"], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: a > span: an element with tabindex inside <a>: move the <span> out of the <a>"
    ])
}

@Test func aLinkWithoutHrefInsideALinkIsStillALink() {
  let page = A(
    href: "/jobs", children: [A(children: ["Jobs"], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == ["Pages/Jobs.swift:42: a > a: <a> inside <a>: move the <a> out of the <a>"])
}

@Test func interactiveContentInsideAButtonIsRefused() {
  let page = Main(children: [
    Form(children: [
      Button(children: [
        A(href: "/jobs", children: ["Jobs"], fileID: "Pages/Jobs.swift", line: 42)
      ])
    ])
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: main > form > button > a: interactive content inside <button>: move the <a> out of the <button>"
    ])
}

@Test func aHiddenInputInsideAButtonIsNotInteractive() {
  #expect(lines(Button(children: ["Delete", Input(name: "id", type: .hidden, value: "7")])) == [])
}

@Test func anElementWithTabindexInsideAButtonIsRefused() {
  let page = Button(children: [
    Span(tabindex: -1, children: ["Save"], fileID: "Pages/Jobs.swift", line: 42)
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: button > span: an element with tabindex inside <button>: move the <span> out of the <button>"
    ])
}

@Test func aFormInsideAFormIsRefused() {
  let page = Form(children: [Form(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: form > form: <form> inside <form>: move the <form> out of the <form>"
    ])
}

@Test func aLabelInsideALabelIsRefused() {
  let page = Label(children: [Label(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: label > label: <label> inside <label>: move the <label> out of the <label>"
    ])
}

@Test func aControlInsideALabelForAnotherIsRefused() {
  let page = Label(
    for: "email", children: [Input(id: "name", fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: label > input#name: <input> inside a <label> for another element \"email\": move the <input> out of the label, or point the label's for: at it"
    ])
}

/// The label rule's fix says whose label it is, so a refusal of the name beside it would ask for a second label.
@Test func aControlInTheLabelOfAnotherIsNotRefusedForItsNameToo() {
  let page = document([
    Label(for: "email", children: [Input(fileID: "Pages/Jobs.swift", line: 42)]),
    Input(id: "email", aria: ARIA(label: "Email")),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > label > input: <input> inside a <label> for another element \"email\": move the <input> out of the label, or point the label's for: at it"
    ])
}

@Test func aSecondControlInsideALabelIsRefused() {
  let page = Label(children: ["Size", Input(), Select(fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: label > select: a second labelable <select> inside one <label>: move the <select> out of the label: a label labels one control"
    ])
}

@Test func aLabelsOwnControlInsideItPasses() {
  #expect(lines(Label(for: "email", children: ["Email", Input(id: "email")])) == [])
  #expect(lines(Label(children: ["Email", Input()])) == [])
}

@Test func aFooterInsideAHeaderIsRefused() {
  let page = Header(children: [Footer(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: header > footer: <footer> inside <header>: move the <footer> out of the <header>"
    ])
}

@Test func aHeadingInsideAnAddressIsRefused() {
  let page = Address(children: [H2(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: address > h2: heading content inside <address>: move the <h2> out of the <address>"
    ])
}

@Test func sectioningContentInsideAnAddressIsRefused() {
  let page = Address(children: [Section(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: address > section: sectioning content inside <address>: move the <section> out of the <address>"
    ])
}

@Test func anAddressInsideAnAddressIsRefused() {
  let page = Address(children: [Address(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: address > address: <address> inside <address>: move the <address> out of the <address>"
    ])
}

@Test func aHeadingInsideAHeaderCellIsRefused() {
  let page = Table(
    rows: .rows([
      Tr(cells: [Th(children: [H3(children: [], fileID: "Pages/Jobs.swift", line: 42)])])
    ]))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: table > tr > th > h3: heading content inside <th>: move the <h3> out of the <th>"
    ])
}

@Test func aHeaderInsideATermIsRefused() {
  let page = Dl(
    groups: .bare([
      DlGroup(
        term: Dt(children: [Header(children: [], fileID: "Pages/Jobs.swift", line: 42)]),
        detail: Dd(children: []))
    ]))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: dl > dt > header: <header> inside <dt>: move the <header> out of the <dt>"
    ])
}

@Test func aHeaderInsideATermOfADivGroupIsRefused() {
  let page = Dl(
    groups: .divs([
      DlDiv(
        group: DlGroup(
          term: Dt(children: [Header(children: [], fileID: "Pages/Jobs.swift", line: 42)]),
          detail: Dd(children: [])))
    ]))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: dl > div > dt > header: <header> inside <dt>: move the <header> out of the <dt>"
    ])
}

@Test func aTableInsideACaptionIsRefused() {
  let inner = Table(rows: .rows([]), fileID: "Pages/Jobs.swift", line: 42)
  let page = Table(caption: Caption(children: [inner]), rows: .rows([]))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: table > caption > table: <table> inside <caption>: move the <table> out of the <caption>"
    ])
}

@Test func aDefinitionInsideADefinitionIsRefused() {
  let page = Dfn(children: [Dfn(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: dfn > dfn: <dfn> inside <dfn>: move the <dfn> out of the <dfn>"
    ])
}

@Test func aProgressInsideAProgressIsRefused() {
  let page = ProgressElement(children: [ProgressElement(fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: progress > progress: <progress> inside <progress>: move the <progress> out of the <progress>"
    ])
}

@Test func aMeterInsideAMeterIsRefused() {
  let page = Meter(
    value: "0.5", children: [Meter(value: "0.2", fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: meter > meter: <meter> inside <meter>: move the <meter> out of the <meter>"
    ])
}

@Test func aVideoInsideAVideosFallbackIsRefused() {
  let inner = Video(resource: .src("/b.mp4"), fileID: "Pages/Jobs.swift", line: 42)
  let page = Video(resource: .src("/a.mp4"), fallback: [inner])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: video > video: <video> inside <video>: move the <video> out of the <video>"
    ])
}

@Test func aNoscriptInsideANoscriptIsRefused() {
  let page = Noscript(children: [Noscript(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: noscript > noscript: <noscript> inside <noscript>: move the <noscript> out of the <noscript>"
    ])
}

@Test func interactiveContentInsideASummaryPasses() {
  let page = Details(
    summary: Summary(children: ["More", A(href: "/help", children: ["help"])]))
  #expect(lines(page) == [])
}

@Test func aMainInsideASectionIsRefused() {
  let page = Section(children: [Main(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: section > main: <main> inside <section>: a main stands only in body, div or an unnamed form: move it out of the <section>"
    ])
}

@Test func aMainInsideANamedFormIsRefused() {
  let page = Form(
    title: "Search", children: [Main(children: [], fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: form > main: <main> inside <form>: a main stands only in body, div or an unnamed form: move it out of the <form>"
    ])
}

@Test func aSecondVisibleMainIsRefused() {
  let page = document([
    Main(children: []), Div(children: [Main(children: [], fileID: "Pages/Jobs.swift", line: 42)]),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > div > main: a second visible <main>: keep one main, or give the others hidden: true"
    ])
  #expect(lines(document([Main(children: []), Main(hidden: true, children: [])])) == [])
}

@Test func anIDWrittenTwiceIsRefused() {
  let page = Div(children: [
    Span(id: "row", children: []),
    Span(id: "row", children: [], fileID: "Pages/Jobs.swift", line: 42),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: div > span:nth-of-type(2): id \"row\" written twice: give each element an id of its own, or build it from what makes the element unique"
    ])
}

@Test func aReferenceToAMissingIDIsRefusedOnADocument() {
  let page = document([
    Label(for: "email", children: ["Email"], fileID: "Pages/Jobs.swift", line: 42)
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > label: for names id \"email\", which no element has: give the element it means that id, or drop the reference"
    ])
}

@Test func aFragmentDoesNotJudgeReferences() {
  #expect(lines(Label(for: "email", children: ["Email"])) == [])
}

@Test func anARIAReferenceToAMissingIDIsRefused() {
  let page = document([
    Input(
      aria: ARIA(describedby: ["hint"], label: "Email"), fileID: "Pages/Jobs.swift", line: 42)
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > input: aria-describedby names id \"hint\", which no element has: give the element it means that id, or drop the reference"
    ])
}

@Test func anHtmxTargetToAMissingIDIsRefused() {
  let page = document([
    Button(hx: Hx(target: .id("list")), children: ["Load"], fileID: "Pages/Jobs.swift", line: 42)
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > button: hx-target names id \"list\", which no element has: give the element it means that id, or drop the reference"
    ])
}

@Test func aFragmentLinkToAMissingIDIsRefused() {
  let page = document([
    A(href: "#", children: ["Top"]), A(href: "#top", children: ["Top"]),
    A(href: "#pricing", children: ["Pricing"], fileID: "Pages/Jobs.swift", line: 42),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > a:nth-of-type(3): href \"#pricing\" names an id no element has: give the element it means the id it names, percent-decoded, or link elsewhere"
    ])
}

/// url.html parses a URL by code point: a fragment starts at a "#" that U+0301 joins to one Character too.
@Test func aFragmentLinkThatStartsWithACombiningScalarIsJudged() {
  let page = document([
    P(id: "\u{301}a", children: ["A"]), A(href: "#\u{301}a", children: ["A"]),
    A(href: "#\u{301}b", children: ["B"], fileID: "Pages/Jobs.swift", line: 42),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > a:nth-of-type(2): href \"#\u{301}b\" names an id no element has: give the element it means the id it names, percent-decoded, or link elsewhere"
    ])
}

@Test func aTemplatesContentsAreAFragmentOfTheirOwn() {
  let page = document([
    Span(id: "row", children: []),
    Template(children: [Span(id: "row", children: []), Label(for: "elsewhere", children: [])]),
  ])
  #expect(lines(page) == [])
}

@Test func anImageWithoutASourceIsRefused() {
  let page = Img(alt: .text("Logo"), fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: img: <img> without src or srcset: give it src: or srcset:"
    ])
}

@Test func aSourceWithoutMediaOrTypeBeforeAnotherIsRefused() {
  let page = Picture(
    sources: [ImageSource(srcset: "/a.avif"), ImageSource(type: "image/webp", srcset: "/a.webp")],
    img: Img(alt: .text("Logo"), src: "/a.png"), fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: picture: <source> 1 is followed by another source but has no media or type, so the ones after it are never chosen: give it type:, or attributes: [Attribute(name: \"media\", value: …)]"
    ])
}

@Test func twoDefaultSubtitleTracksAreRefused() {
  let page = Video(
    resource: .src("/a.mp4"),
    tracks: [
      Track(
        src: "/en.vtt",
        attributes: [
          Attribute(name: "default", value: nil), Attribute(name: "kind", value: "captions"),
          Attribute(name: "srclang", value: "en"),
        ]),
      Track(
        src: "/fr.vtt",
        attributes: [
          Attribute(name: "default", value: nil), Attribute(name: "srclang", value: "fr"),
        ]),
    ], fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: video: a second default <track> of kind subtitles or captions in one <video>: mark one of them default"
    ])
}

/// HTML matches the keyword of a track's kind with ASCII case ignored.
@Test func aTracksKindIsReadWhateverItsCase() {
  func track(_ kind: StaticString, _ attributes: [Attribute]) -> Track {
    Track(src: "/en.vtt", attributes: [Attribute(name: "kind", value: "\(kind)")] + attributes)
  }
  func rules(_ tracks: [Track]) -> [String] {
    Video(resource: .src("/a.mp4"), tracks: tracks).check().map(\.rule)
  }
  let withNoLanguage = ["<track> of kind subtitles without srclang"]
  #expect(rules([track("subtitles", [])]) == withNoLanguage)
  #expect(rules([track("Subtitles", [])]) == withNoLanguage)
  #expect(rules([track("Captions", [])]) == [])
  let isDefault = Attribute(name: "default", value: nil)
  #expect(
    rules([track("chapters", [isDefault]), track("Chapters", [isDefault])]) == [
      "a second default <track> of kind chapters in one <video>"
    ])
  #expect(
    rules([track("captions", [isDefault]), track("CAPTIONS", [isDefault])]) == [
      "a second default <track> of kind subtitles or captions in one <video>"
    ])
}

@Test func aSubtitleTrackWithoutALanguageIsRefused() {
  let page = Video(
    resource: .src("/a.mp4"), tracks: [Track(src: "/en.vtt", fileID: "Pages/Jobs.swift", line: 42)])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: video > track: <track> of kind subtitles without srclang: give it attributes: [Attribute(name: \"srclang\", value: \"en\")]"
    ])
}

@Test func aRowGroupHeaderOutsideARowGroupIsRefused() {
  let page = Table(
    rows: .rows([
      Tr(cells: [Th(scope: .rowgroup, children: [], fileID: "Pages/Jobs.swift", line: 42)])
    ]))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: table > tr > th: <th scope=rowgroup> outside a row group: put its row in a Tbody, Thead or Tfoot, or give it scope: .row"
    ])
}

@Test func aColumnGroupHeaderOutsideAColumnGroupIsRefused() {
  let page = Table(
    colgroups: [Colgroup(cols: [Col()])],
    rows: .rows([
      Tr(cells: [
        Th(scope: .colgroup, children: []),
        Th(scope: .colgroup, children: [], fileID: "Pages/Jobs.swift", line: 42),
      ])
    ]))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: table > tr > th:nth-of-type(2): <th scope=colgroup> outside a column group: give the table a Colgroup over its column, or give it scope: .col"
    ])
}

@Test func aSecondBaseIsRefused() {
  let page = document(
    head: [Base(href: "/"), Base(href: "/app/", fileID: "Pages/Jobs.swift", line: 42)], [])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: head > base:nth-of-type(2): a second <base>: keep one base element"
    ])
}

@Test func ariaHiddenOnAFocusableElementIsRefused() {
  let page = Button(aria: ARIA(hidden: true), children: [], fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: button: aria-hidden=\"true\" on a focusable <button>: drop it, or take the element out of the focus order"
    ])
}

@Test func ariaHiddenOnTheBodyIsRefused() {
  let page = Document(
    lang: "en", head: Head(title: "Jobs"),
    body: Body(aria: ARIA(hidden: true), fileID: "Pages/Jobs.swift", line: 42))
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body: aria-hidden=\"true\" on <body>: drop it: the whole page would be hidden"
    ])
}

@Test func aRoleTheElementDoesNotAllowIsRefused() {
  let page = Button(role: .heading, children: ["Jobs"], fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: button: role=heading on <button>: ARIA in HTML allows <button> only button, checkbox, combobox, gridcell, link, menuitem, menuitemcheckbox, menuitemradio, option, radio, separator, slider, switch, tab, treeitem: use one, or another element"
    ])
}

@Test func aRoleARIAInHTMLAllowsButDoesNotRecommendPasses() {
  #expect(lines(Dialog(role: .dialog, children: ["Saved"])) == [])
}

@Test func aRoleOnAnElementThatTakesNoneIsRefused() {
  let page = Input(type: .hidden, role: .button, fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: input: role=button on <input>: ARIA in HTML allows <input> no role: drop role:"
    ])
}

/// ARIA in HTML gives some elements a second row a value chooses (an `a` without `href`, an `img` named by an empty
/// alt alone, an `input` with a `list`, a `select` showing several options), and `h1`–`h6` one row between them: each
/// is judged by the row that holds for it.
@Test(arguments: [
  (
    A(aria: ARIA(label: "Jobs"), children: ["Jobs"], fileID: "Pages/Jobs.swift", line: 42)
      as any Node,
    [
      "Pages/Jobs.swift:42: a: aria-label on <a> of role generic: WAI-ARIA prohibits it on role generic: drop it, or give the element a role that takes it"
    ]
  ),
  // Without href an area may be a button; with one, only a link.
  (Area(alt: "Jobs", role: .button, fileID: "Pages/Jobs.swift", line: 42), []),
  (
    Img(alt: .decorative, src: "/rule.png", role: .button, fileID: "Pages/Jobs.swift", line: 42),
    [
      "Pages/Jobs.swift:42: img: role=button on <img>: ARIA in HTML allows <img> only none, presentation: use one, or another element"
    ]
  ),
  (
    Input(list: "jobs", type: .text, role: .searchbox, fileID: "Pages/Jobs.swift", line: 42),
    [
      "Pages/Jobs.swift:42: input: role=searchbox on <input>: ARIA in HTML allows <input> only combobox: use one, or another element"
    ]
  ),
  (
    Select(
      multiple: true, name: "jobs", role: .menu, options: [], fileID: "Pages/Jobs.swift", line: 42),
    [
      "Pages/Jobs.swift:42: select: role=menu on <select>: ARIA in HTML allows <select> only listbox: use one, or another element"
    ]
  ),
  (
    H2(role: .button, children: ["Jobs"], fileID: "Pages/Jobs.swift", line: 42),
    [
      "Pages/Jobs.swift:42: h2: role=button on <h2>: ARIA in HTML allows <h2> only heading, none, presentation, tab: use one, or another element"
    ]
  ),
])
func anElementIsJudgedByTheRowItsValuesChoose(page: any Node, want: [String]) {
  #expect(lines(page) == want)
}

@Test func anARIAAttributeOnAnElementThatTakesNoneIsRefused() {
  let page = Input(type: .hidden, aria: ARIA(label: "Id"), fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: input: aria-label on <input>: ARIA in HTML allows <input> no aria-* attribute: drop it"
    ])
}

@Test func anARIAAttributeButHiddenOnABreakIsRefused() {
  let page = Br(aria: ARIA(label: "gap"), fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: br: aria-label on <br>: ARIA in HTML allows <br> only aria-hidden: drop it"
    ])
}

@Test func aPropertyTheRoleInheritsPasses() {
  let page = Button(
    role: .menuitemcheckbox, aria: ARIA(checked: .false, posinset: 2, setsize: 3),
    children: ["Bold"])
  #expect(lines(page) == [])
}

@Test func anARIAAttributeTheRoleDoesNotSupportIsRefused() {
  let page = Button(
    aria: ARIA(checked: .true), children: ["Save"], fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: button: aria-checked on <button> of role button: role button does not support it: drop it, or give the element a role that does"
    ])
}

@Test func anARIAAttributeTheRoleProhibitsIsRefused() {
  let page = Span(aria: ARIA(label: "Status"), children: [], fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: span: aria-label on <span> of role generic: WAI-ARIA prohibits it on role generic: drop it, or give the element a role that takes it"
    ])
}

@Test func anARIAAttributeOnAnElementWithNoRoleIsRefused() {
  let page = SVG(aria: ARIA(checked: .true), children: [], fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: svg: aria-checked on <svg>, which has no role: only global aria-* attributes stand here: drop it, or give the element a role that takes it"
    ])
}

/// html-aria.html prohibits naming an abbr, which has no role of which WAI-ARIA would say the same.
@Test func namingAnElementARIAInHTMLProhibitsNamingIsRefused() {
  let page = Abbr(
    aria: ARIA(label: "HyperText Markup Language"), children: ["HTML"],
    fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: abbr: aria-label on <abbr>: ARIA in HTML prohibits naming <abbr>: put the text in its content, or use an element that is named"
    ])
  #expect(lines(Abbr(title: "HyperText Markup Language", children: ["HTML"])) == [])
}

@Test func namingAnElementWhoseRoleWAIARIAProhibitsNamingIsRefused() {
  let page = Code(aria: ARIA(label: "Snippet"), children: [], fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: code: aria-label on <code> of role code: WAI-ARIA prohibits it on role code: drop it, or give the element a role that takes it"
    ])
}

private let unnamedLink =
  "Pages/Jobs.swift:42: a: <a href> with no accessible name: give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)"

@Test func aLinkWithNoAccessibleNameIsRefused() {
  let page = A(href: "/jobs", children: [], fileID: "Pages/Jobs.swift", line: 42)
  #expect(lines(page) == [unnamedLink])
}

@Test func aButtonOfAnIconAloneIsRefused() {
  let page = Button(
    children: [
      SVG(
        viewBox: ViewBox(minX: 0, minY: 0, width: 24, height: 24), children: [Path(d: "M5 12h14")])
    ],
    fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: button: <button> with no accessible name: give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)"
    ])
}

/// accname-1.2.html reads the value of an embedded range where the user adjusts it, which a progress bar's is not.
@Test func aButtonHoldingAProgressBarAloneIsRefused() {
  let page = Button(
    children: [
      Span(role: .progressbar, aria: ARIA(valuenow: "40", valuetext: "40%"), children: [])
    ],
    fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: button: <button> with no accessible name: give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)"
    ])
}

@Test func whitespaceADecorativeImageAndHiddenTextNameNoLink() {
  let page = A(
    href: "/jobs",
    children: [
      " ", Img(alt: .decorative, src: "/i.png"), Span(hidden: true, children: ["Jobs"]),
      Span(aria: ARIA(hidden: true), children: ["Jobs"]),
      Datalist(options: [Option(text: "Jobs")]),
    ], fileID: "Pages/Jobs.swift", line: 42)
  #expect(lines(page) == [unnamedLink])
}

/// Each names its link or button by one of accname 1.2's steps (or html-aam's label of a button).
@Test func aLinkOrButtonNamedAnyWayPasses() {
  let help: ID = "help"
  let page = Div(children: [
    A(href: "/a", children: [Span(children: [Em(children: ["Jobs"])])]),
    A(href: "/b", children: [Img(alt: .text("Jobs"), src: "/i.png")]),
    A(href: "/c", aria: ARIA(label: "Jobs"), children: []),
    A(href: "/d", aria: ARIA(labelledby: [help]), children: []),
    A(href: "/e", title: "Jobs", children: []),
    A(href: "/f", children: [Span(title: "Jobs", children: [])]),
    A(href: "/g", children: [Span(role: .img, aria: ARIA(label: "Jobs"), children: [])]),
    A(href: "/h", children: [SVG(children: [SVGTitle(text: "Jobs")])]),
    Label(for: "save", children: ["Save"]),
    Button(id: "save", children: []),
    Label(children: ["Save", Button(children: [])]),
    P(id: help, children: ["Help"]),
    A(children: []),
  ])
  #expect(lines(page) == [])
}

private struct Badge: Phrasing {
  func render(into writer: inout HTMLWriter) {}
}

/// Decision 36.
@Test func aLinkHoldingWhatTheCheckCannotReadPasses() {
  let page = Div(children: [
    A(href: "/a", children: [Raw(reason: "a test", html: "Jobs")]),
    A(href: "/b", children: [Badge()]),
  ])
  #expect(lines(page) == [])
}

@Test func aButtonNotRenderedAtLoadPasses() {
  let page = Div(children: [
    Dialog(children: [Button(children: [])]),
    Div(hidden: true, children: [Button(children: [])]),
    Div(popover: .auto, children: [Button(children: [])]),
    Details(summary: Summary(children: ["More"]), children: [Button(children: [])]),
    Template(children: [Button(children: [])]),
  ])
  #expect(lines(page) == [])
}

@Test func aButtonInAnOpenDialogOrDetailsSummaryIsJudged() {
  let page = Div(children: [
    Dialog(open: true, children: [Button(children: [], fileID: "Pages/Jobs.swift", line: 42)]),
    Details(
      summary: Summary(children: [
        "More", Button(children: [], fileID: "Pages/Jobs.swift", line: 43),
      ])
    ),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: div > dialog > button: <button> with no accessible name: give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)",
      "Pages/Jobs.swift:43: div > details > summary > button: <button> with no accessible name: give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)",
    ])
}

/// A button in a label is named by the label's words, as a form's control is.
@Test func aButtonWhoseLabelHasNoWordsIsRefused() {
  let button = Button(id: "save", children: [], fileID: "Pages/Jobs.swift", line: 42)
  let refusal =
    "button#save: <button> with no accessible name: give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)"
  #expect(lines(Label(children: [button])) == ["Pages/Jobs.swift:42: label > " + refusal])
  #expect(
    lines(document([Label(for: "save", children: []), button])) == [
      "Pages/Jobs.swift:42: body > " + refusal
    ])
}

/// `tag` at line 42, with no label.
private func unlabelled(_ tag: String, path: String) -> String {
  "Pages/Jobs.swift:42: \(path): <\(tag)> with no accessible name: write a Label(for: …, children: [...]) whose for: is the <\(tag)>'s id: (give it one if it has none), or give the <\(tag)> aria: ARIA(label: …), or hidden: true where the page never shows it"
}

/// `tag` at line 42, its label at line 41.
private func labelledByNoWords(_ tag: String, path: String) -> String {
  "Pages/Jobs.swift:42: \(path): <\(tag)> with no accessible name: its <label> at Pages/Jobs.swift:41 has no words, hidden ones aside: give that label text, or give the <\(tag)> aria: ARIA(label: …)"
}

private func input(_ type: InputType? = nil, placeholder: String? = nil) -> Input {
  Input(placeholder: placeholder, type: type, fileID: "Pages/Jobs.swift", line: 42)
}

@Test func aControlWithNoAccessibleNameIsRefused() {
  let controls: [(control: any Phrasing, tag: String)] = [
    (input(), "input"),
    (Select(options: [Option(text: "S")], fileID: "Pages/Jobs.swift", line: 42), "select"),
    (Textarea(text: "Hello", fileID: "Pages/Jobs.swift", line: 42), "textarea"),
  ]
  for (control, tag) in controls {
    #expect(lines(document([control])) == [unlabelled(tag, path: "body > \(tag)")])
    // What the control itself holds is no word of the label around it.
    let label = Label(children: [control], fileID: "Pages/Jobs.swift", line: 41)
    #expect(lines(label) == [labelledByNoWords(tag, path: "label > \(tag)")])
    #expect(lines(document([label])) == [labelledByNoWords(tag, path: "body > label > \(tag)")])
  }
}

/// Decision 36: the check reads no stylesheet, so the refusal of a control a class may hide names `hidden: true`, which it
/// reads.
@Test func aControlAClassMayHideIsRefusedWithHiddenAsAWayOut() {
  let shown = Input(type: .file, class: ["hidden"], fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(document([shown])) == [
      "Pages/Jobs.swift:42: body > input: <input> with no accessible name: write a Label(for: …, children: [...]) whose for: is the <input>'s id: (give it one if it has none), or give the <input> aria: ARIA(label: …), or hidden: true where the page never shows it"
    ])
  let hidden = Input(type: .file, class: ["hidden"], hidden: true)
  #expect(lines(document([hidden])) == [])
}

/// WCAG 2's 4.1.2 asks a name of the types ARIA in HTML gives no role too.
@Test(arguments: [
  InputType.checkbox, .color, .date, .datetimeLocal, .email, .file, .month, .number, .password,
  .radio, .range, .search, .tel, .text, .time, .url, .week,
])
func anInputOfEachTypeAUserFillsIsRefusedWithNoAccessibleName(type: InputType) {
  #expect(lines(document([input(type)])) == [unlabelled("input", path: "body > input")])
}

@Test func aControlWhoseLabelsByItsIDHaveNoWordsIsRefused() {
  let words: [[any Phrasing]] = [
    [], [" "], [Span(hidden: true, children: ["Email"])], [Img(alt: .decorative, src: "/i.png")],
    [Datalist(options: [Option(text: "a@b.example")])],
  ]
  for children in words {
    let page = document([
      Label(for: "email", children: children, fileID: "Pages/Jobs.swift", line: 41),
      Input(id: "email", fileID: "Pages/Jobs.swift", line: 42),
    ])
    #expect(lines(page) == [labelledByNoWords("input", path: "body > input#email")])
  }
}

@Test func aBlankPlaceholderNamesNoControl() {
  let label = Label(
    children: [input(placeholder: " ")], fileID: "Pages/Jobs.swift", line: 41)
  #expect(lines(label) == [labelledByNoWords("input", path: "label > input")])
  #expect(
    lines(document([input(placeholder: " ")])) == [unlabelled("input", path: "body > input")])
  let area = Textarea(
    placeholder: "", aria: ARIA(placeholder: " "), text: "", fileID: "Pages/Jobs.swift", line: 42)
  #expect(lines(document([area])) == [unlabelled("textarea", path: "body > textarea")])
}

/// html-aam-1.0.html's 4.1.1 names a control by its placeholder, and its 4.1.7 another by none.
@Test func aPlaceholderNamesNoControlOfAnotherType() {
  #expect(
    lines(document([input(.date, placeholder: "Birthday")])) == [
      unlabelled("input", path: "body > input")
    ])
}

@Test func aLabelInATemplateOrForAnotherControlNamesNoControl() {
  let page = document([
    Template(children: [Label(for: "email", children: ["Email"]), Badge()]),
    Raw(reason: "a test", html: "<template><label for=email>Email</label></template>"),
    Raw(reason: "a test", html: "<label for=other id=other>Other</label><b for=email></b>"),
    Input(id: "email", fileID: "Pages/Jobs.swift", line: 42),
  ])
  #expect(lines(page) == [unlabelled("input", path: "body > input#email")])
}

/// A site's own node may write a label for an id, which a control without one cannot be; and a control in a typed
/// label stands in none a `Raw` opens.
@Test func aLabelTheCheckCannotReadNamesNoControlItCannotReach() {
  let noID = document([Div(children: [Badge()]), input()])
  #expect(lines(noID) == [unlabelled("input", path: "body > input")])
  let inALabel = document([
    Raw(reason: "a test", html: "<label>Email"),
    Label(children: [input()], fileID: "Pages/Jobs.swift", line: 41),
  ])
  #expect(lines(inALabel) == [labelledByNoWords("input", path: "body > label > input")])
}

func jobsPage() -> Document {
  let search: ID = "search"
  let results: ID = "results"
  let hint: ID = "search-hint"
  return document(
    head: [
      Meta(name: "viewport", content: "width=device-width"),
      Link(href: "/site.css", rel: "stylesheet"),
    ],
    [
      Header(children: [
        Nav(
          aria: ARIA(label: "Main"),
          children: [
            Ul(items: [
              Li(children: [A(href: "/", children: ["Home"])]),
              Li(children: [A(href: "#jobs", children: ["Jobs"])]),
            ])
          ])
      ]),
      Main(children: [
        H1(children: ["Jobs"]),
        Form(
          action: "/jobs", method: .get,
          children: [
            Label(for: search, children: ["Search"]),
            Input(name: "q", type: .search, id: search, aria: ARIA(describedby: [hint])),
            P(id: hint, children: ["A title or a city."]),
            Button(
              type: .submit, hx: Hx(request: .get("/jobs"), target: .id(results)),
              children: ["Search"]),
          ]),
        Section(
          id: "jobs",
          children: [
            H2(children: ["Open"]),
            Table(
              caption: Caption(children: ["Open jobs"]),
              head: Thead(rows: [
                Tr(cells: [
                  Th(scope: .col, children: ["Title"]),
                  Th(scope: .col, children: ["City"]),
                ])
              ]),
              rows: .bodies([
                Tbody(
                  id: results,
                  rows: [
                    Tr(cells: [Td(children: ["Baker"]), Td(children: ["Taipei"])])
                  ])
              ])),
          ]),
      ]),
      Footer(children: [P(children: [Small(children: ["2026"])])]),
    ])
}

@Test func aCleanPageHasNoRefusals() {
  #expect(lines(jobsPage()) == [])
}

@Test func readmesPageHasNoRefusals() {
  #expect(lines(page) == [])
}

@Test func theLargePagesHaveNoRefusals() {
  #expect(lines(largePage()) == [])
  #expect(lines(structuredPage()) == [])
  #expect(lines(interactivePage()) == [])
}

@Test func aRowGroupHeaderInATbodyPasses() {
  let page = Table(
    rows: .bodies([Tbody(rows: [Tr(cells: [Th(scope: .rowgroup, children: ["Q1"])])])]))
  #expect(lines(page) == [], "a tbody is a row group")
}

@Test func aSourceWithATypeBeforeAnotherPasses() {
  let page = Picture(
    sources: [ImageSource(type: "image/avif", srcset: "/a.avif"), ImageSource(srcset: "/a.webp")],
    img: Img(alt: .text("Logo"), src: "/a.png"))
  #expect(lines(page) == [], "a type lets the browser pass over the source")
}

@Test func aSourceWhoseMediaIsAllBeforeAnotherIsRefused() {
  let page = Picture(
    sources: [
      ImageSource(srcset: "/a.avif", attributes: [Attribute(name: "media", value: " ALL ")]),
      ImageSource(srcset: "/a.webp"),
    ],
    img: Img(alt: .text("Logo"), src: "/a.png"), fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: picture: <source> 1 is followed by another source but has no media or type, so the ones after it are never chosen: give it type:, or attributes: [Attribute(name: \"media\", value: …)]"
    ], "media all, in any case and trimmed, is no media")
}

@Test func aDocumentsReferenceRefusalsFollowItsOtherRefusals() {
  let page = document([
    A(href: "#nowhere", children: ["Jobs"], fileID: "Pages/Jobs.swift", line: 41),
    Img(alt: .text("Logo"), fileID: "Pages/Jobs.swift", line: 42),
  ])
  #expect(
    lines(page) == [
      "Pages/Jobs.swift:42: body > img: <img> without src or srcset: give it src: or srcset:",
      "Pages/Jobs.swift:41: body > a: href \"#nowhere\" names an id no element has: give the element it means the id it names, percent-decoded, or link elsewhere",
    ])
}

@Test func anElementsARIARefusalsAreInNameOrder() {
  let page = Input(
    type: .hidden, aria: ARIA(keyshortcuts: "k", label: "Id", roledescription: "r", selected: true),
    fileID: "Pages/Jobs.swift", line: 42)
  #expect(
    lines(page)
      == ["aria-keyshortcuts", "aria-label", "aria-roledescription", "aria-selected"].map {
        "Pages/Jobs.swift:42: input: \($0) on <input>: ARIA in HTML allows <input> no aria-* attribute: drop it"
      }, "refusals come in the same order on every run")
}
