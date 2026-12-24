import Testing
@_spi(Raw) import TypedHTML

@Test func rawWritesItsHTMLUnescaped() {
  #expect(
    P(children: [
      "a < b ", Raw(reason: "a vendor's badge", html: "<x-badge>&nbsp;</x-badge>"),
    ])
    .render().html == "<p>a &lt; b <x-badge>&nbsp;</x-badge></p>")
}

@Test func anInlineScriptWritesItsSourceUnescaped() {
  #expect(
    InlineScript(
      type: "application/ld+json", reason: "structured data for search engines",
      source: #"{"name": "A & B"}"#
    ).render().html == #"<script type="application/ld+json">{"name": "A & B"}</script>"#)
}

@Test func aScriptFetchesItsSource() {
  #expect(
    Script(
      src: "/app.js", type: "module", async: true, crossorigin: .anonymous, integrity: "sha384-x"
    )
    .render().html
      == #"<script src="/app.js" type="module" async crossorigin="anonymous" integrity="sha384-x"></script>"#
  )
}

@Test func aStyleWritesItsSourceUnescaped() {
  #expect(
    Style(attributes: [Attribute(name: "media", value: "print")], source: "a > b { color: #000 }")
      .render().html
      == #"<style media="print">a > b { color: #000 }</style>"#)
}

@Test func aTemplateHoldsAnyNode() {
  #expect(
    Template(id: "row", children: [Tr(cells: [Td(children: ["x"])])]).render().html
      == #"<template id="row"><tr><td>x</td></tr></template>"#)
}

@Test func aNoscriptHoldsFlowFallback() {
  #expect(
    Body(children: [Noscript(children: [P(children: ["Turn on JavaScript"])])]).render().html
      == "<body><noscript><p>Turn on JavaScript</p></noscript></body>")
}

/// parsing.html, "in body": where scripting is on, a noscript's content is raw text to the first "</noscript", an
/// attribute's quotes included.
@Test func anAttributeValueCannotEndANoscript() {
  #expect(
    Noscript(children: [Img(alt: .text("</noscript><img src=x>"), src: "/p.jpg")]).render().html
      == #"<noscript><img alt="&lt;/noscript&gt;&lt;img src=x&gt;" src="/p.jpg"></noscript>"#)
}

@Test func aStyleHoldingANoscriptsEndTagIsRefusedAndNotWritten() {
  let line = #line + 1
  let style = Style(source: "a::after { content: '</NoScript>' }")
  #expect(
    missingRefusal(
      style, line: line,
      ending:
        #"Style source holds "</noscript", which ends a noscript around the style element: write its "<" as \3C in CSS"#
    ) == nil)
  #expect(style.render().html == "<style></style>")
}

@Test func anInlineScriptHoldingANoscriptsEndTagIsRefusedAndNotWritten() {
  let line = #line + 1
  let script = InlineScript(reason: "test", source: "let s = '</NoScript>'")
  #expect(
    missingRefusal(
      script, line: line,
      ending:
        #"InlineScript source holds "</noscript", which ends a noscript around the script element: write its "<" as \x3C in a string (\u003C in JSON)"#
    ) == nil)
  #expect(script.render().html == "<script></script>")
}

@Test func aRawWithAnEmptyReasonIsRefused() {
  let line = #line + 1
  let p = P(children: [Raw(reason: " ", html: "<x-badge></x-badge>")])
  #expect(missingRefusal(p, line: line, holding: "Words \" \" are empty or whitespace") == nil)
}

@Test func anInlineScriptWithAnEmptyReasonIsRefused() {
  let line = #line + 1
  let script = InlineScript(reason: "", source: "let s = 1")
  #expect(missingRefusal(script, line: line, holding: "Words \"\" are empty or whitespace") == nil)
}

@Test func anInlineScriptGivenScriptsOwnAttributeIsRefusedNamingScript() {
  let line = #line + 1
  let script = InlineScript(
    attributes: [Attribute(name: "src", value: "/app.js")], reason: "test", source: "")
  #expect(
    missingRefusal(
      script, line: line,
      ending:
        "InlineScript's attributes give src, which TypedHTML decides for InlineScript: only Script takes it, as Script(src:)"
    ) == nil)
  // Written, src would load a script in place of the source.
  #expect(script.render().html == "<script></script>")
}

/// Decisions 29 and 53: a source that would end or change the element is not written, and is taken once written as the
/// refusal says.
@Test(arguments: [
  ("let s = '<!--'", "<!--"), ("let s = '<ScRipt>'", "<script"),
  ("let s = '</SCRIPT><p>x'", "</script"),
])
func anInlineScriptWhoseSourceEndsOrChangesItIsRefusedAndNotWritten(source: String, held: String) {
  let script = InlineScript(
    reason: "test", source: source, fileID: "Pages/Home.swift", line: 12)
  #expect(
    script.check().map(\.withValue) == [
      #"Pages/Home.swift:12: script: InlineScript source holds "\#(held)", which ends or changes the script element: write its "<" as \x3C in a string (\u003C in JSON)"#
    ])
  #expect(script.render().html == "<script></script>")
  let mended = source.replacing("<", with: #"\x3C"#)
  let taken = InlineScript(reason: "test", source: mended)
  #expect(taken.check() == [])
  #expect(taken.render().html == "<script>\(mended)</script>")
}

@Test func aStyleHoldingItsEndTagIsRefusedAndNotWritten() {
  let style = Style(
    source: "a::after { content: '</Style>' }", fileID: "Pages/Home.swift", line: 12)
  #expect(
    style.check().map(\.withValue) == [
      #"Pages/Home.swift:12: style: Style source holds "</style", which ends the element: write its "<" as \3C in CSS"#
    ])
  #expect(style.render().html == "<style></style>")
  let mended = #"a::after { content: '\3C/Style>' }"#
  let taken = Style(source: mended)
  #expect(taken.check() == [])
  #expect(taken.render().html == "<style>\(mended)</style>")
}
