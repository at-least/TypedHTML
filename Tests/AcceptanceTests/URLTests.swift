import Testing
import TypedHTML

// Decision 67.

/// The URL standard's basic URL parser reads the scheme of each as `javascript`.
private let scriptURLs = [
  "javascript:alert(1)", "java\nscript:alert(1)", "\u{1} JaVaScRiPt:x", "javascript:",
  "\t java\tscr\r\nipt\n:alert(1)", "javascript:\u{301}x",
]

/// None of these has it.
private let otherURLs = [
  "/javascript:", "#javascript:", "javascript", "?u=javascript:x", "java script:x",
  "javascript\u{301}:x", "\u{A0}javascript:x", "vbscript:x", "https://example.com/a b",
]

/// url.html's basic URL parser takes the C0 controls and spaces off both ends, and nothing is left of these.
private let blankURLs = ["", " ", "\t\n", "\u{0} \u{1F}"]

private struct Taker: CustomTestStringConvertible {
  let testDescription: String
  /// How often it writes the URL.
  let count: Int
  let make: @Sendable (URLValue) -> any Node
}

private let site: StaticString = "Pages/Jobs.swift"

private func taker(
  _ name: String, count: Int = 1, _ make: @escaping @Sendable (URLValue) -> any Node
) -> Taker {
  Taker(testDescription: name, count: count, make: make)
}

private func hx(_ name: String, _ request: @escaping @Sendable (URLValue) -> HxRequest) -> Taker {
  taker("Hx \(name)") {
    Div(hx: Hx(request: request($0), fileID: site, line: 42), children: [])
  }
}

private let takers: [Taker] = [
  taker("A") { A(href: $0, children: ["x"], fileID: site, line: 42) },
  taker("Form") { Form(action: $0, children: [], fileID: site, line: 42) },
  taker("Button") { Button(formaction: $0, children: ["x"], fileID: site, line: 42) },
  taker("Input", count: 2) {
    Input(formaction: $0, src: $0, type: .image, fileID: site, line: 42)
  },
  taker("Iframe") { Iframe(src: $0, fileID: site, line: 42) },
  taker("Script") { Script(src: $0, fileID: site, line: 42) },
  taker("Embed") { Embed(src: $0, fileID: site, line: 42) },
  taker("Link") { Link(href: $0, rel: "icon", fileID: site, line: 42) },
  taker("Img") { Img(alt: .decorative, src: $0, fileID: site, line: 42) },
  taker("Video", count: 2) {
    Video(poster: $0, resource: .src($0), fileID: site, line: 42)
  },
  taker("Audio") { Audio(resource: .src($0), fileID: site, line: 42) },
  taker("MediaSource") {
    Video(resource: .sources([MediaSource(src: $0, fileID: site, line: 42)]))
  },
  taker("Blockquote") { Blockquote(cite: $0, children: [], fileID: site, line: 42) },
  taker("Use") { SVG(children: [Use(href: $0, fileID: site, line: 42)]) },
  hx("get") { .get($0) }, hx("post") { .post($0) }, hx("put") { .put($0) },
  hx("patch") { .patch($0) }, hx("delete") { .delete($0) },
]

private let attributeFix =
  ": a browser runs a javascript: address as script in the page: judge an address from data before giving it to the attribute, letting pass the schemes the page means (https:, http:, mailto:), and leave the attribute out otherwise; what a click runs goes in a Script file"

private let fix =
  ": a browser runs a javascript: address as script in the page: judge an address from data before making it a URLValue, letting pass the schemes the page means (https:, http:, mailto:), and write its text without a link otherwise; what a click runs goes in a Script file"

private func refusals(_ node: any Node, by read: (any Node) -> [Refusal]) -> [String] {
  read(node).map(\.withValue).filter { $0.contains("javascript: address") }
}

@Test(arguments: takers)
private func aScriptURLIsRefusedWhereItIsTakenAndNotWritten(taker: Taker) {
  for url in scriptURLs {
    let node = taker.make(URLValue(url))
    let rendered = node.render()
    #expect(!rendered.html.lowercased().contains("script:"), "\(url.debugDescription)")
    #expect(rendered.html.contains(#"="about:invalid""#), "\(rendered.html)")
    let want = Array(
      repeating: "Pages/Jobs.swift:42: URLValue \(url.debugDescription)\(fix)", count: taker.count)
    #expect(rendered.refusals.map(\.withValue) == want)
    #expect(rendered.refusals.map(\.value) == want.map { _ in url })
    #expect(refusals(node) { $0.check() }.count == taker.count)
  }
}

@Test(arguments: takers)
private func aURLOfAnotherSchemeIsWrittenAsGiven(taker: Taker) {
  for url in otherURLs {
    let rendered = taker.make(URLValue(url)).render()
    #expect(rendered.refusals.isEmpty, "\(url.debugDescription)")
    #expect(rendered.html.contains("=\"\(url)\""), "\(rendered.html)")
  }
}

@Test func aURLIsBlankWhereTheParserReadsNothingOfIt() {
  #expect(blankURLs.map { URLValue($0).isBlank } == blankURLs.map { _ in true })
  let filled = otherURLs + scriptURLs + ["#", " / ", "\u{A0}", "\u{3000}", "\u{7F}"]
  #expect(filled.filter { URLValue($0).isBlank } == [])
}

private struct FilledTaker: CustomTestStringConvertible {
  let testDescription: String
  /// The words of the refusal before the URL and those after "or leave ".
  let field: String
  let leave: String
  let make: @Sendable (URLValue) -> any Node

  init(
    _ field: String, leave: String, make: @escaping @Sendable (URLValue) -> any Node
  ) {
    testDescription = field
    self.field = field
    self.leave = leave
    self.make = make
  }
}

/// Each attribute whose value indices.html's table gives as "Valid non-empty URL potentially surrounded by spaces".
private let filledTakers: [FilledTaker] = [
  FilledTaker("Form action", leave: "action: out to send the form to the page itself") {
    Form(action: $0, children: [], fileID: site, line: 42)
  },
  FilledTaker("Button formaction", leave: "formaction: out to send the form to its own action:") {
    Button(formaction: $0, children: ["x"], fileID: site, line: 42)
  },
  FilledTaker("Input formaction", leave: "formaction: out to send the form to its own action:") {
    Input(formaction: $0, type: .submit, fileID: site, line: 42)
  },
  FilledTaker("Input src", leave: "the Input out") {
    Input(src: $0, type: .image, fileID: site, line: 42)
  },
  FilledTaker("Iframe src", leave: "src: out") { Iframe(src: $0, fileID: site, line: 42) },
  FilledTaker("Embed src", leave: "src: out") { Embed(src: $0, fileID: site, line: 42) },
  FilledTaker("Img src", leave: "the Img out") {
    Img(alt: .decorative, src: $0, fileID: site, line: 42)
  },
  FilledTaker("Link href", leave: "the Link out") {
    Link(href: $0, rel: "icon", fileID: site, line: 42)
  },
  FilledTaker("Script src", leave: "the Script out") { Script(src: $0, fileID: site, line: 42) },
  FilledTaker("Track src", leave: "the Track out") {
    Video(
      resource: .src("/v.mp4"),
      tracks: [
        Track(
          src: $0, attributes: [Attribute(name: "srclang", value: "en")], fileID: site, line: 42)
      ])
  },
  FilledTaker("MediaSource src", leave: "the MediaSource out") {
    Video(resource: .sources([MediaSource(src: $0, fileID: site, line: 42)]))
  },
  FilledTaker("Video poster", leave: "poster: out") {
    Video(poster: $0, resource: .src("/v.mp4"), fileID: site, line: 42)
  },
  FilledTaker("Video src", leave: "the Video out") {
    Video(resource: .src($0), fileID: site, line: 42)
  },
  FilledTaker("Audio src", leave: "the Audio out") {
    Audio(resource: .src($0), fileID: site, line: 42)
  },
]

@Test(arguments: filledTakers)
private func aBlankURLIsRefusedWhereHTMLTakesNone(taker: FilledTaker) {
  for url in blankURLs {
    let node = taker.make(URLValue(url))
    let refusals = node.render().refusals
    #expect(
      refusals.map(\.withValue) == [
        "Pages/Jobs.swift:42: \(taker.field) \(url.debugDescription): it is blank, where HTML takes no blank URL: give its address, or leave \(taker.leave)"
      ])
    #expect(refusals.map(\.value) == [url])
  }
}

/// A link to the page itself, the page's own base and source of a quotation, and a request to the page's address.
@Test(arguments: takers.filter { !filledNames.contains($0.testDescription) })
private func aBlankURLIsWrittenWhereItIsThePageItself(taker: Taker) {
  for url in blankURLs.prefix(2) {
    let rendered = taker.make(URLValue(url)).render()
    #expect(rendered.refusals.isEmpty, "\(url.debugDescription)")
    #expect(rendered.html.contains("=\"\(url)\""), "\(rendered.html)")
  }
}

private let filledNames: Set<String> = [
  "Form", "Button", "Input", "Iframe", "Script", "Embed", "Link", "Img", "Video", "Audio",
  "MediaSource",
]

/// A kit names the value it was given, and the element's refusal stands at that line (decision 48).
@Test func aNamedBlankURLIsRefusedAtItsName() {
  let src = URLValue(" ").named("Avatar src", fileID: site, line: 7)
  #expect(
    Img(alt: .decorative, src: src).render().refusals.map(\.withValue) == [
      #"Pages/Jobs.swift:7: Avatar src: Img src " ": it is blank, where HTML takes no blank URL: give its address, or leave the Img out"#
    ])
}

@Test func aPicturesDataURLIsWritten() {
  let img = Img(alt: .decorative, src: "data:image/gif;base64,R0lGODlhAQABAAAAACw=")
  #expect(img.check() == [])
  #expect(img.render().html == #"<img alt="" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=">"#)
}

@Test func aScriptURLWrittenAsALiteralIsRefused() {
  let line = #line + 1
  let link = A(href: "javascript:void(0)", children: ["Menu"])
  #expect(
    missingRefusal(link, line: line, ending: #"URLValue "javascript:void(0)""# + fix) == nil)
}

private struct Card: FlowPart {
  let href: URLValue
  let showsLink: Bool
  let line: UInt

  var content: [any Flow] {
    [
      showsLink
        ? A(href: href.named("Card href", line: line), children: ["Read"])
        : Span(children: [KitRefusal(refusing: href, line: line)])
    ]
  }
}

/// Decisions 48 and 53: a value a part takes, passed on under its parameter's name or written into no element.
@Test func aScriptURLAPartTakesIsRefusedAtTheSitesLine() {
  let url = URLValue("javascript:x")
  let line = #line + 1
  let shown = Div(children: [Card(href: url, showsLink: true, line: #line)])
  #expect(
    missingRefusal(shown, line: line, ending: #": Card href: URLValue "javascript:x""# + fix)
      == nil)
  let hidden = Div(children: [Card(href: url, showsLink: false, line: UInt(line))])
  #expect(missingRefusal(hidden, line: line, ending: #": URLValue "javascript:x""# + fix) == nil)
}

/// A kit compares the page's address with each link's (decision 39).
@Test func twoRefusedURLsAreEqualOnlyWhenTheirTextsAre() {
  #expect(URLValue("javascript:a") != URLValue("javascript:b"))
  #expect(URLValue("javascript:a") != "about:invalid")
  #expect(Set([URLValue("javascript:a"), URLValue("javascript:a").named("x"), "/"]).count == 2)
}

/// A site may ask before it builds the page.
@Test func aSiteAsksWhetherAURLIsRefused() {
  #expect(!KitRefusal(refusing: URLValue("javascript:x")).check().isEmpty)
  #expect(KitRefusal(refusing: URLValue("https://example.com")).check().isEmpty)
}

@Test(
  arguments: [
    ("data", "javascript:x"), ("data", "java\nscript:x"), ("xlink:href", "javascript:x"),
    ("ping", "/a javascript:x"), ("ping", "java\nscript:x"), ("href", " javascript:x"),
    ("hx-replace-url", "javascript:x"), ("src", "javascript:x"), ("action", "javascript:x"),
    ("formaction", "javascript:x"), ("poster", "javascript:x"), ("cite", "javascript:x"),
  ] as [(StaticString, String)])
func aScriptURLThroughAttributesIsRefusedAndLeftOut(name: StaticString, value: String) {
  let line = #line + 1
  let object = Object(attributes: [Attribute(name: name, value: value)], children: [])
  #expect(
    missingRefusal(
      object, line: line,
      ending: "Object's attributes give \(name) \(value.debugDescription)" + attributeFix) == nil)
  #expect(object.render().html == "<object></object>")
}

@Test func anotherURLOrAnotherTextThroughAttributesIsWritten() {
  let object = Object(
    attributes: [
      Attribute(name: "data", value: "/a.pdf"), Attribute(name: "ping", value: "/a /b"),
      Attribute(name: "x-title", value: "javascript: the parts"),
    ], children: [])
  #expect(object.check() == [])
  #expect(
    object.render().html
      == #"<object data="/a.pdf" ping="/a /b" x-title="javascript: the parts"></object>"#)
}

/// The name's refusal says where the value goes, which judges it there.
@Test func aScriptURLUnderANameThatIsRefusedIsRefusedOnce() {
  let line = #line + 1
  let link = A(attributes: [Attribute(name: "href", value: "javascript:x")], children: ["x"])
  #expect(
    link.render().refusals.map(\.withValue) == [
      "AcceptanceTests/URLTests.swift:\(line): A's attributes give href, which TypedHTML decides for A: pass it as href:"
    ])
}

/// htmx reads `data-hx-replace-url` as `hx-replace-url`; the other names it reads under `data-` are refused whole.
@Test func aScriptURLThroughDatasetIsRefusedAndLeftOut() {
  let line = #line + 1
  let div = Div(
    dataset: [DataAttribute(name: "hx-replace-url", value: "javascript:x")], children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        #"Div's dataset gives data-hx-replace-url, which htmx reads as hx-replace-url, "javascript:x""#
        + attributeFix) == nil)
  #expect(div.render().html == "<div></div>")
  let attributeLine = #line + 1
  let attribute = Div(attributes: [Attribute(name: "data-hx-replace-url", value: "javascript:x")])
  #expect(
    attribute.check().map(\.withValue) == [
      #"AcceptanceTests/URLTests.swift:\#(attributeLine): div: Div's attributes give data-hx-replace-url, which htmx reads as hx-replace-url, "javascript:x""#
        + attributeFix
    ])
  #expect(attribute.render().html == "<div></div>")
  let written = Div(
    dataset: [
      DataAttribute(name: "hx-replace-url", value: "/a"),
      DataAttribute(name: "x", value: "javascript:x"),
    ], children: [])
  #expect(written.check() == [])
}

/// semantics.html, "set the frozen base URL": `about:invalid` parses, so it would be kept, and no relative address of the
/// page resolved. With no `href` the document's own address is the base.
@Test(arguments: scriptURLs)
func aRefusedBaseURLIsLeftOut(url: String) {
  let base = Base(href: URLValue(url), target: "_top", fileID: site, line: 42)
  #expect(
    base.render().refusals.map(\.withValue) == [
      "Pages/Jobs.swift:42: URLValue \(url.debugDescription)\(fix)"
    ])
  #expect(refusals(base) { $0.check() }.count == 1)
  #expect(base.render().html == #"<base target="_top">"#)
  #expect(Base(href: "/docs/").render().html == #"<base href="/docs/">"#)
}

/// htmx pushes `about:invalid` before it swaps the response in, and the browser throws.
@Test(arguments: scriptURLs)
func aRefusedPushURLPushesNothing(url: String) {
  let div = Div(hx: Hx(pushURL: .url(URLValue(url)), fileID: site, line: 42), children: [])
  #expect(
    div.render().refusals.map(\.withValue) == [
      "Pages/Jobs.swift:42: URLValue \(url.debugDescription)\(fix)"
    ])
  #expect(div.check().count == 1)
  #expect(div.render().html == #"<div hx-push-url="false"></div>"#)
}
