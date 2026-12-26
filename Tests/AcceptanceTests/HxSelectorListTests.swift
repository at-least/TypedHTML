import Testing
import TypedHTML

// Decision 27: how querySelectorAllExt of htmx 2.0.11 takes a selector and a list of them apart.

private let place: StaticString = "Pages/Jobs.swift"

private func refusals(_ hx: Hx) -> [String] {
  Div(hx: hx, children: []).check().map(\.withValue)
}

private func refusals(from selector: HxSelector) -> [String] {
  refusals(Hx(trigger: [HxTrigger(.click, from: .element(selector), fileID: place, line: 42)]))
}

/// The start tag as htmx reads its attributes.
private func written(_ hx: Hx) -> String {
  Div(hx: hx, children: []).render().html
    .replacing("&lt;", with: "<").replacing("&gt;", with: ">")
}

/// htmx splits a value at each comma but one between "<" and "/>", which it takes off, so a selector that holds a comma,
/// wherever it stands, is written between them, after a keyword too.
@Test(arguments: [
  ":is(header, body, main)", "[title='a,body,b']", "[title='a, b']", "form,fieldset", #"a\,b"#,
  "form, closest fieldset", "a,\u{FF9E}b",
])
func aSelectorThatHoldsACommaIsWrittenBetweenHtmxsMarks(css: String) {
  let selector = HxSelector.css("\(css)")
  let hx = Hx(
    target: .closest("\(css)"), indicator: [.find("\(css)"), .css("p")],
    disabledElt: [.next("\(css)"), .previous("\(css)")], include: [selector, .inherit],
    swapOOB: .bySelector(.innerHTML, "\(css)"))
  #expect(refusals(hx) == [])
  #expect(
    written(hx)
      == "<div hx-target=\"closest <\(css)/>\" hx-indicator=\"find <\(css)/>, p\" hx-disabled-elt=\"next <\(css)/>, previous <\(css)/>\" hx-include=\"<\(css)/>, inherit\" hx-swap-oob=\"innerHTML:<\(css)/>\"></div>"
  )
}

@Test func aSyncsAndAScrollsSelectorThatHoldsACommaIsWrittenBetweenHtmxsMarks() {
  let hx = Hx(
    swap: HxSwap(
      .innerHTML, scroll: .topOf("[title='a,b']"), show: .bottomOf(":is(header,main)")),
    sync: HxSync(.closest("form,fieldset"), strategy: .abort))
  #expect(refusals(hx) == [])
  #expect(
    written(hx)
      == "<div hx-swap=\"innerHTML scroll:<[title='a,b']/>:top show:<:is(header,main)/>:bottom\" hx-sync=\"closest <form,fieldset/>:abort\"></div>"
  )
}

/// `select:` and a trigger's `target:` are CSS to htmx, which reads no mark there, and an id's comma is an escape.
@Test func aSelectorThatHtmxDoesNotSplitIsWrittenAsItIs() {
  let hx = Hx(
    target: .id("a,b"), trigger: [HxTrigger(.click, target: "th,td")], select: "h1,p",
    include: [.css("form .field"), .closest("tr")])
  #expect(refusals(hx) == [])
  #expect(
    written(hx)
      == ##"<div hx-target="#a\00002cb" hx-trigger="click target:(th,td)" hx-select="h1,p" hx-include="form .field, closest tr"></div>"##
  )
}

private let theCSSAlone =
  ": give the CSS alone, as in \"form,fieldset\": the \"<\" before a selector and the \"/>\" after it are htmx's marks, which are written for you where the selector needs them"

/// Two marks around a selector would be one of them read as CSS.
@Test(arguments: ["<form,fieldset/>", " <form/>", "form,<fieldset/>", "<[title='a']/>"])
func aSelectorGivenWithHtmxsMarksIsRefused(css: String) {
  let want = "Pages/Jobs.swift:42: div: CSSSelector \"\(css)\"\(theCSSAlone)"
  for hx in [
    Hx(target: .css("\(css)"), fileID: place, line: 42),
    Hx(include: [.closest("\(css)"), .css("p")], fileID: place, line: 42),
    Hx(sync: HxSync(.find("\(css)")), fileID: place, line: 42),
    Hx(select: "\(css)", fileID: place, line: 42),
    Hx(swapOOB: .bySelector(.innerHTML, "\(css)"), fileID: place, line: 42),
    Hx(trigger: [HxTrigger(.click, target: "\(css)", fileID: place, line: 42)]),
  ] {
    #expect(refusals(hx) == [want])
  }
  #expect(refusals(from: .closest("\(css)")) == [want])
}

private let marksInAString =
  ": htmx counts each \"<\" and each \"/>\" in its strings among the marks that it puts around a selector, and splits it, or the list that it stands in, at another comma: write them as CSS's escapes, as in "
private let marksInAnHxSelector =
  marksInAString
  + ##".css(#"[title='a \00003c\000020b']"#) for the title "a < b" and .css(#"[title='a\00002f>b']"#) for the title "a/>b""##
private let marksInASwapsSelector =
  marksInAString
  + ##"#"[title='a\00003cb']"# for the title "a<b" and #"[title='a\00002f>b']"# for the title "a/>b""##

/// htmx counts the "<" and the "/>" of the whole list, those of a string too, and reads the items after an odd one as
/// one selector with it. After the last item none is lost.
@Test(arguments: [
  (HxSelector.css("[title='a<b']"), "css", "[title='a<b']"),
  (.css("[title='a/>b']"), "css", "[title='a/>b']"),
  (.closest("[title='a<b,c']"), "closest", "[title='a<b,c']"),
])
func aMarkInAStringThatJoinsTheNextItemIsRefused(
  selector: HxSelector, name: String, text: String
) {
  let want =
    "Pages/Jobs.swift:42: div: HxSelector.\(name)(\(text.debugDescription))\(marksInAnHxSelector)"
  let list = [selector, .closest("#w")]
  for hx in [
    Hx(include: list, fileID: place, line: 42), Hx(indicator: list, fileID: place, line: 42),
    Hx(disabledElt: list, fileID: place, line: 42),
  ] {
    #expect(refusals(hx) == [want])
  }
  #expect(refusals(Hx(target: selector, include: [.closest("#w"), selector])) == [])
}

/// The "/>" of a string ends the mark before the selector, and the comma after it splits the selector itself.
@Test func aMarkInAStringThatEndsHtmxsBeforeACommaIsRefusedWhereverItStands() {
  let css = "[title='a/>b,c']"
  let argument = "(\(css.debugDescription))"
  for (hx, want) in [
    (
      Hx(target: .css("\(css)"), fileID: place, line: 42),
      "HxSelector.css\(argument)\(marksInAnHxSelector)"
    ),
    (
      Hx(include: [.find("\(css)")], fileID: place, line: 42),
      "HxSelector.find\(argument)\(marksInAnHxSelector)"
    ),
    (
      Hx(sync: HxSync(.next("\(css)")), fileID: place, line: 42),
      "HxSelector.next\(argument)\(marksInAnHxSelector)"
    ),
    (
      Hx(swapOOB: .bySelector(.innerHTML, "\(css)"), fileID: place, line: 42),
      "Hx swapOOB: .bySelector's selector \(css.debugDescription)\(marksInASwapsSelector)"
    ),
    (
      Hx(swap: HxSwap(.innerHTML, show: .topOf("\(css)"), fileID: place, line: 42)),
      "HxSwap show: selector \(css.debugDescription)\(marksInASwapsSelector)"
    ),
  ] {
    #expect(refusals(hx) == ["Pages/Jobs.swift:42: div: \(want)"])
  }
  #expect(refusals(Hx(target: .css("[title='a,b/>c']"))) == [])
  #expect(refusals(Hx(target: .css("[title='<a/>,b']"))) == [])
}

/// htmx looks for the word in the whole attribute, whatever its marks and its keywords.
@Test func inheritBetweenTwoCommasOfAListsSelectorIsRefused() {
  let css = "[title='a, inherit ,b']"
  for (hx, name, label) in [
    (Hx(include: [.css("\(css)")], fileID: place, line: 42), "css", "include"),
    (Hx(indicator: [.closest("\(css)")], fileID: place, line: 42), "closest", "indicator"),
    (
      Hx(disabledElt: [.css("p"), .find("\(css)")], fileID: place, line: 42), "find", "disabledElt"
    ),
  ] {
    #expect(
      refusals(hx) == [
        ##"Pages/Jobs.swift:42: div: HxSelector.\##(name)(\##(css.debugDescription)) holds the word inherit between two commas, for which htmx adds what an ancestor's \##(label) names: give .inherit as an item of the list where that is meant, or, in a string, write a comma beside the word as CSS's escape, as in .css(#"[title='a\00002cinherit,b']"#) for the title "a,inherit,b""##
      ])
  }
  #expect(refusals(Hx(target: .css("\(css)"), sync: HxSync(.css("\(css)")))) == [])
  for css in ["inherit,a", "a,inherit", "[title='a,inherit b,c']"] {
    #expect(refusals(Hx(include: [.closest("\(css)")])) == [])
  }
}

private let anEscapedComma =
  ##"where the comma stands in a string or a name, write it as CSS's escape, as in .css(#"[title='a\00002c\000020b']"#) for the title "a, b" and .css(#".a\00002c  b"#), with two spaces, for a b in an element of the class "a,""##

/// The parser of hx-trigger starts a string at the "/" of a mark, so in `from:` htmx splits at each comma, and a piece
/// that is one of these, or begins with a keyword and its space, is no CSS to it.
@Test(arguments: [
  "[title='a,body,b']", "a, document ,b", "a,window", "a,root", "a,host", "a,next", "a,previous",
  "a,nextElementSibling", "a,\u{FEFF}previousElementSibling", "a,closest b", "a,find b",
  "a,next b", "a,previous b", "[title='a, b']", "[title=\"a ,b\"]", #"[title="a\", b"]"#,
  "[title='a,<b/>,c']", #".a\, b"#, ".a\\,\tb", #".a\,"#, #"a,b\,"#,
])
func aCommaOfATriggersSourceThatChangesItIsRefused(css: String) {
  #expect(
    refusals(from: .css("\(css)")) == [
      "Pages/Jobs.swift:42: div: HxSelector.css(\(css.debugDescription)) in from: is split by htmx at its commas, one in brackets or in a string too, and a piece of it is then read as another: give each selector an HxTrigger of its own, or, \(anEscapedComma)"
    ])
}

@Test(arguments: [
  (HxSelector.closest("form,fieldset"), "closest", "form,fieldset"),
  (.find("a, b"), "find", "a, b"),
  (.next("[title='a,b']"), "next", "[title='a,b']"), (.previous("a,b"), "previous", "a,b"),
])
func aCommaOfATriggersSourceAfterAKeywordIsRefused(
  selector: HxSelector, name: String, css: String
) {
  #expect(
    refusals(from: selector) == [
      "Pages/Jobs.swift:42: div: HxSelector.\(name)(\(css.debugDescription)) in from: is split by htmx at its commas, one in brackets or in a string too, and what follows one is read without \(name): name the elements by a class, or, \(anEscapedComma)"
    ])
}

/// htmx joins the pieces that begin with no word of its own by commas again.
@Test(arguments: [
  "th,td", "form, .field", "[title='a,b']", "[title='a,this b']", "[title='a,inherit b']",
  "[title='a,closest']", "[title='a,next-b']", "[title='a,inherit,b']", "[title='a<b, body, c']",
  #"[title='a\00002cbody']"#,
  #".a\,b"#, "a , b", #".a\,b , c"#, #".a\00002c  b"#,
])
func aCommaOfATriggersSourceThatChangesNothingIsTaken(css: String) {
  #expect(refusals(from: .css("\(css)")) == [])
  #expect(
    written(Hx(trigger: [HxTrigger(.click, from: .element(.css("\(css)")))]))
      == "<div hx-trigger=\"click from:\(css.contains(",") || css.contains(" ") ? "(\(css))" : css)\"></div>"
  )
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
