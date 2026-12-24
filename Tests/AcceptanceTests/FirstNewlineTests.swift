import Testing
@_spi(Raw) import TypedHTML

// Decision 12: the parser drops one newline that comes right after the start tag of a textarea or a pre, so the page
// writes one before content that begins with one.

private let texts: [(text: String, written: String)] = [
  ("\nfoo", "\n\nfoo"), ("\n", "\n\n"), ("\n\nfoo", "\n\n\nfoo"),
  // The parser makes each of these one newline before it drops one.
  ("\r\nfoo", "\n\r\nfoo"), ("\rfoo", "\n\rfoo"),
  ("", ""), ("foo\n", "foo\n"), (" \nfoo", " \nfoo"), ("\tfoo", "\tfoo"),
  ("\u{2028}foo", "\u{2028}foo"),
]

@Test(arguments: texts.map(\.text)) func aTextareasFirstNewlineIsKept(text: String) throws {
  let written = try #require(texts.first { $0.text.utf8.elementsEqual(text.utf8) }).written
  let html = Textarea(text: text).render().html
  #expect(
    html.utf8.elementsEqual("<textarea>\(written)</textarea>".utf8), "\(html.debugDescription)")
}

@Test(arguments: texts.map(\.text)) func aPresFirstNewlineIsKept(text: String) throws {
  let written = try #require(texts.first { $0.text.utf8.elementsEqual(text.utf8) }).written
  let html = Pre(children: [text]).render().html
  #expect(html.utf8.elementsEqual("<pre>\(written)</pre>".utf8), "\(html.debugDescription)")
}

private struct Listing: PhrasingPart {
  let lines: [String]

  var content: [any Phrasing] {
    lines.map { $0 }
  }
}

private struct Unread: Phrasing {
  func render(into writer: inout HTMLWriter) {
    Div(children: ["x"]).render(into: &writer)
    Pre(children: ["\na"]).render(into: &writer)
    "\nb".render(into: &writer)
  }
}

/// The first text of a `Pre` is the first the parser reads, wherever the tree holds it, unless a tag stands before it.
private let pres: [(children: [any Phrasing], written: String)] = [
  ([Listing(lines: ["\na", "\nb"])], "\n\na\nb"),
  ([Listing(lines: []), "", String?.none, ["", "\na"], "\nb"], "\n\na\nb"),
  ([Listing(lines: ["", "\na"])], "\n\na"),
  ([Raw(reason: "a highlighter's lines", html: "\n<b>a</b>")], "\n\n<b>a</b>"),
  ([Code(children: ["\na"])], "<code>\na</code>"),
  ([Code(children: []), "\na"], "<code></code>\na"),
  ([Raw(reason: "a comment", html: "<!-- -->"), "\na"], "<!-- -->\na"),
  (["a", "\nb"], "a\nb"),
  ([Textarea(text: "\na")], "<textarea>\n\na</textarea>"),
]

@Test(arguments: pres.indices) func onlyANewlineRightAfterAPresStartTagIsWrittenTwice(row: Int) {
  let (children, written) = pres[row]
  #expect(Pre(children: children).render().html == "<pre>\(written)</pre>")
}

@Test func aNewlineAfterAnotherElementsStartTagOrAPresEndTagIsWrittenAsGiven() {
  #expect(
    Div(children: ["\na", Pre(id: "p"), "\nb"]).render().html
      == "<div>\na<pre id=\"p\"></pre>\nb</div>")
}

/// A node of a site's own renders a node after another in one call, so the whole of the `Pre`, the place where its
/// content starts too, waits on the writer's stack behind the `Div`'s children.
@Test func aPreANodeOfTheSitesOwnRendersKeepsItsFirstNewline() {
  #expect(
    Div(children: ["x", Unread()]).render().html == "<div>x<div>x</div><pre>\n\na</pre>\nb</div>")
}
