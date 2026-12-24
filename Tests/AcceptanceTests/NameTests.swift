import Testing
import TypedHTML

// Decisions 42 and 43.

@Test func wordsAreTextWrittenEscaped() {
  let label: Words = "Save & \("close")"
  #expect(Button(children: [label]).render().html == "<button>Save &amp; close</button>")
}

@Test func wordsInterpolateWordsAsTheirText() {
  let title: Words = "Jobs"
  let wordmark: Words = "Acme"
  let page: Words = "\(title) - \(wordmark)"
  #expect(
    Head(title: page).render().html
      == #"<head><meta charset="utf-8"><title>Jobs - Acme</title></head>"#)
}

// Decision 52.
@Test func textMadeAtRunTimeIsWordsOrTheWordsThatStandIn() {
  let rows = ["Abbey Road", "", " \n"]
  let titles = rows.map { Head(title: Words($0) ?? "Untitled").render().html }
  #expect(
    titles == [
      #"<head><meta charset="utf-8"><title>Abbey Road</title></head>"#,
      #"<head><meta charset="utf-8"><title>Untitled</title></head>"#,
      #"<head><meta charset="utf-8"><title>Untitled</title></head>"#,
    ])
}

@Test func wordsInterpolateANumber() {
  let page = 3
  let total = ""
  let label: Words = "Page \(page) of \(Words(total) ?? "many")"
  #expect(Button(children: [label]).render().html == "<button>Page 3 of many</button>")
}

@Test func wordsAreADataAttributesValue() {
  let label: Words = "Status"
  let html = Td(dataset: [DataAttribute(name: "label", value: label)], children: []).render().html
  #expect(html == #"<td data-label="Status"></td>"#)
}

@Test func aDataAttributesLiteralValueMayBeEmpty() {
  #expect(
    Div(dataset: [DataAttribute(name: "stack", value: "")], children: []).render().html
      == #"<div data-stack=""></div>"#)
}

@Test func wordsNameWhatTheSpecificationsGiveAName() {
  let html = Img(
    alt: .text("A <cat>"), src: "/cat.png", title: "Tabby",
    aria: ARIA(label: "Cat", roledescription: "photo")
  ).render().html
  #expect(
    html
      == #"<img alt="A &lt;cat&gt;" src="/cat.png" title="Tabby" aria-label="Cat" aria-roledescription="photo">"#
  )
}

@Test func aFormNameIsTheNameAnIDSpells() {
  let email: ID = "email"
  let html = Input(name: FormName(email), id: email).render().html
  #expect(html == #"<input name="email" id="email">"#)
}

@Test func aFormNameMayHoldWhatAnIDMayNot() {
  #expect(Input(name: "user[first name]").render().html == #"<input name="user[first name]">"#)
}

@Test func emptyWordsInARIAAreRefusedAndRendered() {
  let label: Words = ""
  let line = #line + 1
  let button = Button(aria: ARIA(label: label), children: ["Close"])
  #expect(missingRefusal(button, line: line, holding: #"Words "" are empty or whitespace"#) == nil)
  #expect(button.render().html == #"<button aria-label="">Close</button>"#)
}

@Test func aWhitespaceTitleIsRefused() {
  let title: Words = " \n"
  let line = #line + 1
  let div = Div(title: title)
  #expect(missingRefusal(div, line: line, holding: "Words \" \\n\" are empty or whitespace") == nil)
  #expect(div.render().html == "<div title=\" \n\"></div>")
}

@Test func anEmptyAltTextIsRefused() {
  let alt: Words = ""
  let line = #line + 1
  let img = Img(alt: .text(alt), src: "/cat.png")
  #expect(missingRefusal(img, line: line, holding: "are empty or whitespace") == nil)
  #expect(img.render().html == #"<img alt="" src="/cat.png">"#)
}

@Test func anEmptyDocumentTitleIsRefused() {
  let title: Words = ""
  let line = #line + 1
  let head = Head(title: title)
  #expect(missingRefusal(head, line: line, holding: "are empty or whitespace") == nil)
  #expect(head.render().html == "<head><meta charset=\"utf-8\"><title></title></head>")
}

@Test func emptyWordsAsAChildAreRefused() {
  let label: Words = ""
  let line = #line + 1
  let button = Button(children: [label])
  #expect(missingRefusal(button, line: line, holding: "are empty or whitespace") == nil)
}

/// Decision 8: a list or an optional stands as one child, at any depth.
@Test func emptyWordsInAListOrAnOptionalChildAreRefused() {
  let blank: Words = ""
  let label = blank.named("Card label", fileID: "Pages/Home.swift", line: 42)
  let list: [Words]? = [label]
  let children: [[any Phrasing]] = [
    [[label]], [[[label]]], [list], [[label as Words?]], [label as Words?],
  ]
  for child in children {
    let p = P(children: child)
    #expect(
      p.check().map(\.withValue) == [
        #"Pages/Home.swift:42: p: Card label: Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#
      ])
    #expect(p.render().refusals.count == 1)
  }
  #expect(P(children: [["Jobs" as Words], [Words]()]).check() == [])
}

@Test func emptyWordsAsATemplateChildAreRefused() {
  let label: Words = ""
  let line = #line + 1
  let template = Template(children: [label])
  #expect(missingRefusal(template, line: line, holding: "are empty or whitespace") == nil)
}

@Test func anEmptySVGTitleIsRefused() {
  let title: Words = ""
  let line = #line + 1
  let svgTitle = SVGTitle(text: title)
  #expect(missingRefusal(svgTitle, line: line, holding: "are empty or whitespace") == nil)
}

@Test func aFormNameThatIsEmptyOrIsindexIsRefused() {
  for name in ["", "isindex"] {
    let controls: [any Node] = [
      Button(name: "\(name)", children: ["Save"]), Fieldset(name: "\(name)"),
      Input(name: "\(name)"), Output(name: "\(name)", children: []),
      Select(name: "\(name)", options: []), Textarea(name: "\(name)", text: ""),
    ]
    let want =
      #"FormName "\#(name)": a form control's name is not empty and not isindex; write the name its form submits, such as "email""#
    for control in controls {
      let refusals = control.check().map(\.withValue).filter { $0.hasSuffix(want) }
      #expect(refusals.count == 1, "\(control.check().map(\.withValue))")
    }
  }
}

@Test func emptyWordsInsideWordsAreRefused() {
  let title: Words = ""
  let page: Words = "\(title) - Acme"
  let line = #line + 1
  let head = Head(title: page)
  #expect(
    missingRefusal(
      head, line: line,
      ending:
        #"Words " - Acme" hold Words that are empty or whitespace: write those words, or leave them out of the interpolation"#
    ) == nil)
}

@Test func emptyWordsAsADataAttributesValueAreRefused() {
  let label: Words = " "
  let line = #line + 1
  let div = Div(dataset: [DataAttribute(name: "label", value: label)], children: [])
  #expect(missingRefusal(div, line: line, holding: #"Words " " are empty or whitespace"#) == nil)
}

@Test func emptyWordsTwoInterpolationsDownAreRefused() {
  let title: Words = ""
  let inner: Words = "\(title) Jobs"
  let page: Words = "\(inner) - Acme"
  let line = #line + 1
  let head = Head(title: page)
  #expect(
    missingRefusal(
      head, line: line,
      ending:
        #"Words " Jobs - Acme" hold Words that are empty or whitespace: write those words, or leave them out of the interpolation"#
    ) == nil)
}

/// Decision 57: a full-width space (what a Chinese or Japanese input method's space bar types), a no-break space and
/// a zero-width one say nothing; a word in any script says something.
@Test(arguments: ["\u{3000}", "\u{00A0}", "\u{200B}", " \u{3000}\u{FEFF} ", "\u{2003}\u{200D}"])
func textOfUnicodeWhitespaceOrNothingVisibleIsBlank(text: String) {
  #expect(Words(text) == nil)
}

/// Decision 48: a kit is answered by the rule that the library refuses blank words by.
@Test func wordsAreBlankWhereTheLibraryRefusesThemAsBlank() {
  let nothing: Words = ""
  let blank: [Words] = ["", " ", " \n", "\u{3000}", "\u{200B}", "\(nothing)", "\(nothing) "]
  let filled: [Words] = ["a", "\u{3000}王", "\(0)", "\(nothing) - Acme"]
  #expect(blank.map(\.isBlank) == blank.map { _ in true })
  #expect(filled.map(\.isBlank) == filled.map { _ in false })
  for words in blank + filled {
    let rules = Div(children: [words]).check().map(\.rule)
    #expect(rules.contains { $0.hasPrefix("Words are empty") } == words.isBlank)
  }
}

/// `"\(nothing)"` is blank and holds blank words, and is one fault.
@Test func wordsBlankAsAWholeHaveOneRefusalWhateverTheyWereJoinedFrom() {
  let nothing: Words = ""
  for words in ["\(nothing)", "\(nothing) ", "\(nothing)\(nothing)"] as [Words] {
    let rules = Div(children: [words]).check().map(\.rule)
    #expect(rules.count == 1, "\(rules)")
    #expect(rules.first?.hasPrefix("Words are empty") == true, "\(rules)")
  }
}

/// A kit's part whose fix of a blank label is another spelling of its own.
private struct LabeledBox: FlowPart {
  let label: Words

  var content: [any Flow] {
    label.isBlank
      ? [KitRefusal("LabeledBox label: is blank: a box named elsewhere is LabeledBox(ariaLabel:)")]
      : [Div(children: [label])]
  }
}

@Test(
  arguments: [
    ("Status", []), ("", ["LabeledBox label"]), ("\u{3000}", ["LabeledBox label"]),
    ("\("" as Words) - Acme", ["Words hold Words"]),
  ] as [(Words, [String])])
func aPartThatAsksWhetherItsWordsAreBlankHasOneRefusalOfEach(label: Words, want: [String]) {
  let rules = LabeledBox(label: label).check().map(\.rule)
  #expect(rules.count == want.count, "\(rules)")
  #expect(zip(rules, want).allSatisfy { $0.hasPrefix($1) }, "\(rules)")
}

@Test(arguments: ["王", "\u{3000}王\u{3000}", "😀", "é"])
func textWithAVisibleCharacterIsWords(text: String) {
  #expect(Words(text)?.render().html == text)
}

/// Decision 57: Unicode whitespace or default-ignorable text gives a button or link no accessible name.
@Test(arguments: ["\u{3000}", "\u{00A0}", "\u{200B}", "\u{FEFF}"])
func aButtonOrLinkWithUnicodeBlankTextHasNoAccessibleName(text: String) {
  let button = Button(children: [text])
  #expect(button.check().contains { $0.rule == "<button> with no accessible name" })
  let link = A(href: "/x", children: [text])
  #expect(link.check().contains { $0.rule == "<a href> with no accessible name" })
}

/// Decision 66: the forms typedhtml-lint's refusal of a class made of any text names, held to its words by
/// ClassRuleTests.
@Test func aClassIsALiteralWhereItsTypeIsDeclared() {
  let tone: Class = "card"
  let tones: [Class] = ["card", "wide"]
  #expect(Div(class: ["card"]).render().html == #"<div class="card"></div>"#)
  #expect(Div(class: [tone]).render().html == #"<div class="card"></div>"#)
  #expect(Div(class: tones).render().html == #"<div class="card wide"></div>"#)
}
