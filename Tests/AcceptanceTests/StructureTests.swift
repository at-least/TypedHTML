import Testing
import TypedHTML

@Test func anUnorderedListWritesItsItemsInOrder() {
  let html = Ul(items: [Li(children: ["one"]), Li(children: ["two"])]).render().html
  #expect(html == "<ul><li>one</li><li>two</li></ul>")
}

@Test func anOrderedListsTypeIsWrittenAsItsKeyword() {
  let html = Ol(type: .upperRoman, items: [Li(value: 9, children: [])]).render().html
  #expect(html == #"<ol type="I"><li value="9"></li></ol>"#)
}

@Test func aMenuTakesListItems() {
  #expect(Menu(items: [Li(children: ["Copy"])]).render().html == "<menu><li>Copy</li></menu>")
}

@Test func aDescriptionListWritesEachGroupsTermsThenDetails() {
  let html = Dl(
    groups: .bare([
      DlGroup(term: Dt(children: ["Name"]), detail: Dd(children: ["Ann"])),
      DlGroup(
        term: Dt(children: ["Color"]), otherTerms: [Dt(children: ["Colour"])],
        detail: Dd(children: ["Red"]), otherDetails: [Dd(children: ["Blue"])]),
    ])
  ).render().html
  #expect(
    html
      == "<dl><dt>Name</dt><dd>Ann</dd><dt>Color</dt><dt>Colour</dt><dd>Red</dd><dd>Blue</dd></dl>")
}

@Test func aDescriptionListWritesEachGroupInADivWithItsAttributes() {
  let html = Dl(
    groups: .divs([
      DlDiv(
        class: ["row"],
        group: DlGroup(term: Dt(children: ["Name"]), detail: Dd(children: ["Ann"]))),
      DlDiv(
        group: DlGroup(term: Dt(children: ["Color"]), detail: Dd(children: ["Red"]))),
    ])
  ).render().html
  #expect(
    html
      == #"<dl><div class="row"><dt>Name</dt><dd>Ann</dd></div><div><dt>Color</dt><dd>Red</dd></div></dl>"#
  )
}

@Test func aTableWritesCaptionColumnsHeadBodiesAndFootInOrder() {
  let html = Table(
    caption: Caption(children: ["Sales"]),
    colgroups: [Colgroup(cols: [Col(attributes: [Attribute(name: "span", value: "2")])])],
    head: Thead(rows: [
      Tr(cells: [
        Th(scope: .col, children: ["Month"]), Th(scope: .col, children: ["Total"]),
      ])
    ]),
    rows: .bodies([
      Tbody(rows: [
        Tr(cells: [
          Th(scope: .row, children: ["May"]), Td(children: ["3"]),
        ])
      ])
    ]),
    foot: Tfoot(rows: [Tr(cells: [Td(colspan: 2, children: ["3"])])])
  ).render().html
  #expect(
    html
      == #"<table><caption>Sales</caption><colgroup><col span="2"></colgroup>"#
      + #"<thead><tr><th scope="col">Month</th><th scope="col">Total</th></tr></thead>"#
      + #"<tbody><tr><th scope="row">May</th><td>3</td></tr></tbody>"#
      + #"<tfoot><tr><td colspan="2">3</td></tr></tfoot></table>"#)
}

@Test func aTablesRowsMayStandWithoutATbody() {
  let html = Table(rows: .rows([Tr(cells: [Td(children: ["a"])])])).render().html
  #expect(html == "<table><tr><td>a</td></tr></table>")
}

@Test func aSelectListsOptionsGroupsAndSeparators() {
  let html = Select(
    name: "size",
    options: [
      Option(value: "", text: "Choose"),
      Optgroup(
        label: "Small", options: [Option(value: "xs", text: "Extra small"), Option(text: "S")]),
      Hr(),
      Option(selected: true, value: "l", text: "Large & up"),
    ]
  ).render().html
  #expect(
    html
      == #"<select name="size"><option value="">Choose</option><optgroup label="Small">"#
      + #"<option value="xs">Extra small</option><option>S</option></optgroup><hr>"#
      + #"<option selected value="l">Large &amp; up</option></select>"#)
}

@Test func aDatalistTakesOptions() {
  let html = Datalist(id: "browsers", options: [Option(text: "Safari"), Option(text: "Firefox")])
    .render().html
  #expect(
    html == #"<datalist id="browsers"><option>Safari</option><option>Firefox</option></datalist>"#)
}

@Test func detailsWriteTheirSummaryFirst() {
  let html = Details(
    open: true, summary: Summary(children: [H2(children: ["More"])]),
    children: [P(children: ["Hidden"])]
  ).render().html
  #expect(html == "<details open><summary><h2>More</h2></summary><p>Hidden</p></details>")
}

@Test func aFieldsetWritesItsLegendFirst() {
  let html = Fieldset(
    legend: Legend(children: ["Address"]), children: [Input(name: "street")]
  ).render().html
  #expect(
    html == #"<fieldset><legend>Address</legend><input name="street"></fieldset>"#)
}

@Test func aFiguresCaptionStandsFirstOrLast() {
  let image = Img(alt: .text("A cat"), src: "/cat.png")
  let first = Figure(
    caption: .first(Figcaption(children: ["Cat"])), children: [image]
  ).render().html
  let last = Figure(caption: .last(Figcaption(children: ["Cat"])), children: [image])
    .render().html
  #expect(
    first
      == #"<figure><figcaption>Cat</figcaption><img alt="A cat" src="/cat.png"></figure>"#)
  #expect(
    last == #"<figure><img alt="A cat" src="/cat.png"><figcaption>Cat</figcaption></figure>"#)
}

@Test func aPictureWritesItsSourcesThenItsImage() {
  let html = Picture(
    sources: [ImageSource(type: "image/avif", srcset: "/a.avif")],
    img: Img(alt: .decorative, src: "/a.png")
  ).render().html
  #expect(
    html
      == #"<picture><source type="image/avif" srcset="/a.avif"><img alt="" src="/a.png"></picture>"#
  )
}

@Test func aVideoWithOneSourceWritesItAsSrc() {
  let html = Video(
    controls: true, resource: .src("/clip.mp4"),
    tracks: [
      Track(
        src: "/clip.vtt",
        attributes: [
          Attribute(name: "kind", value: "captions"), Attribute(name: "srclang", value: "en"),
        ])
    ],
    fallback: [A(href: "/clip.mp4", children: ["Download"])]
  ).render().html
  #expect(
    html
      == #"<video controls src="/clip.mp4"><track src="/clip.vtt" kind="captions" srclang="en">"#
      + #"<a href="/clip.mp4">Download</a></video>"#)
}

@Test func anAudioWithSourcesWritesThemFirst() {
  let html = Audio(
    resource: .sources([
      MediaSource(type: "audio/ogg", src: "/a.ogg"), MediaSource(src: "/a.mp3"),
    ])
  ).render().html
  #expect(
    html == #"<audio><source type="audio/ogg" src="/a.ogg"><source src="/a.mp3"></audio>"#)
}

@Test func aRubysParenthesesStandAroundItsAnnotation() {
  let html = Ruby(
    base: ["漢"], parentheses: RubyParentheses(open: Rp(text: "("), close: Rp(text: ")")),
    annotation: Rt(children: ["kan"])
  ).render().html
  #expect(html == "<ruby>漢<rp>(</rp><rt>kan</rt><rp>)</rp></ruby>")
}

@Test func anHgroupWritesParagraphsAroundItsHeading() {
  let html = Hgroup(
    heading: H1(children: ["Title"]), after: [P(children: ["Subtitle"])]
  ).render().html
  #expect(html == "<hgroup><h1>Title</h1><p>Subtitle</p></hgroup>")
}

@Test func aDocumentWritesTheDoctypeLangCharsetAndTitle() {
  let html = Document(
    lang: "en",
    head: Head(
      title: "Home & away",
      children: [Meta(name: "viewport", content: "width=device-width")]),
    body: Body(class: ["dark"], children: [P(children: ["Hi"])])
  ).render().html
  #expect(
    html
      == #"<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Home &amp; away</title>"#
      + #"<meta name="viewport" content="width=device-width"></head>"#
      + #"<body class="dark"><p>Hi</p></body></html>"#)
}
