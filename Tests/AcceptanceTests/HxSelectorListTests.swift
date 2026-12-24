import Testing
import TypedHTML

// Decision 27: how querySelectorAllExt of htmx 2.0.11 takes a selector and a list of them apart.

private let place: StaticString = "Pages/Jobs.swift"

private func refusals(_ hx: Hx) -> [String] {
  Div(hx: hx, children: []).check().map(\.withValue)
}

private let escapeOfAComma =
  "where the comma stands in a string, write it as \\00002c and a space after it as \\000020"

/// A piece that is one of these alone is no CSS to htmx, wherever its commas stand: "[title='a,body,b']" is the body
/// too. One that only begins with "this" or "inherit" is CSS there.
@Test(arguments: [
  ("[title='a,body,b']", "body", #".css("body")"#),
  ("a, document ,b", "document", #".css("document")"#),
  ("a,window", "window", #".css("window")"#), ("a,root", "root", #".css("root")"#),
  ("a,host", "host", #".css("host")"#), ("a,next", "next", ".nextSibling"),
  ("a,previous", "previous", ".previousSibling"),
  ("a,nextElementSibling", "nextElementSibling", ".nextSibling"),
  ("a,\u{FEFF}previousElementSibling", "previousElementSibling", ".previousSibling"),
  (
    "[title='a,inherit,b']", "inherit",
    ".inherit, which stands only in include, indicator or disabledElt"
  ),
  ("a,<body/>", "body", #".css("body")"#), ("a,next b", "next", ".next"),
])
func aWordOfHtmxsBetweenCommasInCSSIsRefused(selector: String, word: String, fix: String) {
  #expect(
    refusals(Hx(include: [.css("\(selector)")], fileID: place, line: 42)) == [
      "Pages/Jobs.swift:42: div: HxSelector.css(\(selector.debugDescription)) holds htmx's keyword \(word) after a comma, at which htmx splits it: give what follows the comma an item of its own, by \(fix), or, \(escapeOfAComma)"
    ])
}

/// The first piece is read so too, and one in "<" and "/>" as what stands between them.
@Test(arguments: [("next,form", "next"), ("<closest form/>", "closest")])
func aKeywordThatBeginsTheFirstPieceIsRefused(selector: String, keyword: String) {
  let refused = refusals(Hx(target: .css("\(selector)"), fileID: place, line: 42))
  #expect(refused.count == 1)
  #expect(refused.first?.contains(" starts with htmx's keyword \(keyword): use ") == true)
}

/// After a comma htmx reads no "this", "inherit" only as a whole piece, and a keyword only before a space.
@Test(arguments: [
  "[title='a,this b']", "[title='a,inherit b']", "[title='a,closest']", "[title='a,next-b']",
  "form, .field", ":is(form,fieldset)", "<[title='a, body, b']/>", #"[title='a\00002cbody']"#,
])
func cssThatHtmxReadsAsItStandsIsTaken(selector: String) {
  #expect(refusals(Hx(target: .css("\(selector)"))) == [])
}

/// htmx trims each piece and joins them with a comma alone: "[title='a, b']" finds the element whose title is "a,b".
@Test(arguments: ["[title='a, b']", "[title=\"a ,b\"]", #"[title="a\", b"]"#])
func whitespaceBesideACommaOfAStringIsRefused(selector: String) {
  #expect(
    refusals(Hx(target: .css("\(selector)"), fileID: place, line: 42)) == [
      "Pages/Jobs.swift:42: div: HxSelector.css(\(selector.debugDescription)): htmx splits it at the comma in its string and takes off the whitespace beside it: write that comma as \\00002c, and a space beside it as \\000020"
    ])
}

/// htmx splits at no comma between "<" and "/>", which it takes off, so this names the nearest of several.
@Test func aKeywordsSelectorBetweenItsMarksIsTakenWhole() {
  let either = HxSelector.closest("<form,fieldset/>")
  let div = Div(
    hx: Hx(target: either, include: [either, .find("<[title='a, b']/>")], sync: HxSync(either)),
    children: [])
  #expect(div.check() == [])
  #expect(
    div.render().html
      == #"<div hx-target="closest &lt;form,fieldset/&gt;" hx-include="closest &lt;form,fieldset/&gt;, find &lt;[title='a, b']/&gt;" hx-sync="closest &lt;form,fieldset/&gt;"></div>"#
  )
  let split = HxSelector.closest("<form/>,<fieldset/>")
  #expect(refusals(Hx(target: split)).count == 1)
}

private let unclosed =
  " stands in a list and holds a \"<\" with no \"/>\" after it, or a \"/>\" with no \"<\" before it, and htmx then splits the list at no comma after it: write the \"<\" as \\00003c and a space after it as \\000020, or the \"/\" as \\00002f"

/// htmx counts the "<" and the "/>" of the whole list, those of a string too, and reads the items after an odd one as
/// one selector with it.
@Test(arguments: [
  (HxSelector.css("[data-n='a<b']"), "css", "[data-n='a<b']"),
  (.css("[data-n='a/>b']"), "css", "[data-n='a/>b']"),
  (.closest("[data-n='<']"), "closest", "[data-n='<']"),
])
func aMarkWithNoPartnerInAListIsRefused(selector: HxSelector, name: String, text: String) {
  let list = [selector, .closest("#w")]
  let want = "Pages/Jobs.swift:42: div: HxSelector.\(name)(\(text.debugDescription))\(unclosed)"
  for hx in [
    Hx(include: list, fileID: place, line: 42), Hx(indicator: list, fileID: place, line: 42),
    Hx(disabledElt: list, fileID: place, line: 42),
  ] {
    #expect(refusals(hx) == [want])
  }
  #expect(refusals(Hx(target: selector, include: [selector])) == [])
  let escaped: [HxSelector] = [.css(#"[data-n='a\00003cb']"#), .id("a<b"), .css("<a,b/>")]
  #expect(refusals(Hx(include: escaped)) == [])
}

/// "this" is htmx's word where it is the whole value, and in a list an element named so, which there is none of.
@Test func thisInAListIsRefusedWhereverAListStands() {
  let list: [HxSelector] = [.this, .find("button")]
  for (hx, label) in [
    (Hx(disabledElt: list, fileID: place, line: 42), "disabledElt"),
    (Hx(include: list, fileID: place, line: 42), "include"),
    (Hx(indicator: list, fileID: place, line: 42), "indicator"),
  ] {
    #expect(
      refusals(hx) == [
        "Pages/Jobs.swift:42: div: Hx \(label): htmx takes .this alone, not in a list: give it alone or name the element"
      ])
  }
}
