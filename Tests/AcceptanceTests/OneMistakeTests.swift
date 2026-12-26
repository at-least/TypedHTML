import Testing
import TypedHTML

// Decision 53: one mistake in one value is told once, however many elements take the value or one made of it, by check()
// and by render() alike. A value is the same by where it was made: two of equal words are two mistakes.

private let site: StaticString = "Pages/Plan.swift"

private func told(_ node: any Node) -> [String] {
  node.check().map(\.withValue)
}

private func logged(_ node: any Node) -> [String] {
  node.render().refusals.map(\.withValue)
}

/// Radios that a part writes, `count` of them, and gives each the page's one value.
private struct Options: FlowPart {
  let count: Int
  let option: @Sendable (Int) -> Input

  var content: [any Flow] {
    [Div(children: (0..<count).map(option))]
  }
}

private struct Handed: CustomTestStringConvertible, Sendable {
  let testDescription: String
  let make: @Sendable (_ count: Int) -> any Node
  /// What an option is written as.
  let html: String
}

private let handed: [Handed] = [
  Handed(
    testDescription: "class:",
    make: { count in
      let tone: Class = "a b"
      return Options(count: count) { _ in
        Input(class: [tone], aria: ARIA(label: "x"), fileID: site, line: 12)
      }
    }, html: #"<input class="a b" aria-label="x">"#),
  Handed(
    testDescription: "class: that the part names",
    make: { count in
      let tone = ("a b" as Class).named("Options class", fileID: site, line: 12)
      return Options(count: count) {
        Input(class: [tone], aria: ARIA(label: "x"), fileID: site, line: UInt($0))
      }
    }, html: #"<input class="a b" aria-label="x">"#),
  Handed(
    testDescription: "name:",
    make: { count in
      let name: FormName = ""
      return Options(count: count) { _ in
        Input(name: name, aria: ARIA(label: "x"), fileID: site, line: 12)
      }
    }, html: #"<input name="" aria-label="x">"#),
  Handed(
    testDescription: "lang:",
    make: { count in
      let language: LanguageTag = "en_US"
      return Options(count: count) { _ in
        Input(lang: language, aria: ARIA(label: "x"), fileID: site, line: 12)
      }
    }, html: #"<input lang="en_US" aria-label="x">"#),
  Handed(
    testDescription: "title:",
    make: { count in
      let title: Words = " "
      return Options(count: count) { _ in
        Input(title: title, aria: ARIA(label: "x"), fileID: site, line: 12)
      }
    }, html: #"<input title=" " aria-label="x">"#),
  Handed(
    testDescription: "aria:",
    make: { count in
      let aria = ARIA(label: " ", fileID: site, line: 11)
      return Options(count: count) { Input(aria: aria, fileID: site, line: UInt($0)) }
    }, html: #"<input aria-label=" ">"#),
  Handed(
    testDescription: "an address of javascript:",
    make: { count in
      let address: URLValue = "javascript:x"
      return Options(count: count) { _ in
        Input(src: address, aria: ARIA(label: "x"), fileID: site, line: 12)
      }
    }, html: #"<input src="about:invalid" aria-label="x">"#),
  Handed(
    testDescription: "a blank address",
    make: { count in
      let address: URLValue = ""
      return Options(count: count) { _ in
        Input(src: address, aria: ARIA(label: "x"), fileID: site, line: 12)
      }
    }, html: #"<input src="" aria-label="x">"#),
  Handed(
    testDescription: "an Attribute",
    make: { count in
      let attribute = Attribute(name: "xData", value: "a", fileID: site, line: 11)
      return Options(count: count) {
        Input(
          aria: ARIA(label: "x"), attributes: [attribute], fileID: site, line: UInt($0))
      }
    }, html: #"<input aria-label="x">"#),
  Handed(
    testDescription: "a DataAttribute",
    make: { count in
      let data = DataAttribute(name: "plan", value: " " as Words, fileID: site, line: 11)
      return Options(count: count) {
        Input(aria: ARIA(label: "x"), dataset: [data], fileID: site, line: UInt($0))
      }
    }, html: #"<input aria-label="x" data-plan=" ">"#),
  Handed(
    testDescription: "hx:, for what its init refused",
    make: { count in
      let hx = Hx(vals: ["a": "1"], params: .not([]), fileID: site, line: 11)
      return Options(count: count) {
        Input(aria: ARIA(label: "x"), hx: hx, fileID: site, line: UInt($0))
      }
    },
    html: #"<input aria-label="x" hx-vals="{&quot;a&quot;:&quot;1&quot;}" hx-params="none">"#),
  Handed(
    testDescription: "hx:, for what the element refuses of it",
    make: { count in
      let hx = Hx(preserve: true)
      return Options(count: count) { _ in
        Input(aria: ARIA(label: "x"), hx: hx, fileID: site, line: 12)
      }
    }, html: #"<input aria-label="x">"#),
  Handed(
    testDescription: "hx: that the part names and adds a question to for each",
    make: { count in
      let hx = Hx(swapOOB: .replace).named("Options hx", fileID: site, line: 12)
      return Options(count: count) {
        Input(
          aria: ARIA(label: "x"), hx: hx.confirming("Sure?"), fileID: site, line: UInt($0))
      }
    }, html: #"<input aria-label="x" hx-confirm="Sure?" hx-swap-oob="true">"#),
  Handed(
    testDescription: "an address that pushURL: refuses, in an Hx of each",
    make: { count in
      let address: URLValue = "unset"
      return Options(count: count) { _ in
        Input(
          aria: ARIA(label: "x"), hx: Hx(pushURL: .url(address), fileID: site, line: 12),
          fileID: site, line: 13)
      }
    }, html: #"<input aria-label="x" hx-push-url="false">"#),
  Handed(
    testDescription: "words that confirm: refuses, in an Hx of each",
    make: { count in
      let question: Words = "unset"
      return Options(count: count) { _ in
        Input(
          aria: ARIA(label: "x"), hx: Hx(confirm: question, fileID: site, line: 12),
          fileID: site, line: 13)
      }
    }, html: #"<input aria-label="x" hx-confirm="unset ">"#),
  Handed(
    testDescription: "a FormName that each makes of an id that is no name",
    make: { count in
      let id: ID = "isindex"
      return Options(count: count) { _ in
        Input(name: FormName(id), aria: ARIA(label: "x"), fileID: site, line: 12)
      }
    }, html: #"<input name="isindex" aria-label="x">"#),
  Handed(
    testDescription: "a FormName that each makes of an id that the part names",
    make: { count in
      let id = ("isindex" as ID).named("Options id", fileID: site, line: 12)
      return Options(count: count) {
        Input(name: FormName(id), aria: ARIA(label: "x"), fileID: site, line: UInt($0))
      }
    }, html: #"<input name="isindex" aria-label="x">"#),
  Handed(
    testDescription: "a FormName that each makes of an id extended to one that is no name",
    make: { count in
      let id = ("is" as ID).extended(by: "index")
      return Options(count: count) { _ in
        Input(name: FormName(id), aria: ARIA(label: "x"), fileID: site, line: 12)
      }
    }, html: #"<input name="isindex" aria-label="x">"#),
  Handed(
    testDescription: "hx: that asks already and is given a question for each",
    make: { count in
      let hx = Hx(confirm: "Really?")
      return Options(count: count) {
        Input(
          aria: ARIA(label: "x"), hx: hx.confirming("Sure?", fileID: site, line: 12),
          fileID: site, line: UInt($0))
      }
    }, html: #"<input aria-label="x" hx-confirm="Sure?">"#),
  Handed(
    testDescription: "hx: that has a swap out of band and is given one for each",
    make: { count in
      let hx = Hx(swapOOB: .bySelector(.innerHTML, ".rows"))
      return Options(count: count) {
        Input(
          aria: ARIA(label: "x"),
          hx: hx.swappingOOB(.bySelector(.innerHTML, ".cards"), fileID: site, line: 12),
          fileID: site, line: UInt($0))
      }
    }, html: #"<input aria-label="x" hx-swap-oob="innerHTML:.cards">"#),
  Handed(
    testDescription: "autocomplete:, for the type of the control",
    make: { count in
      let fill = Autocomplete.field(.email)
      return Options(count: count) { _ in
        Input(autocomplete: fill, type: .radio, aria: ARIA(label: "x"), fileID: site, line: 12)
      }
    }, html: #"<input autocomplete="email" type="radio" aria-label="x">"#),
  Handed(
    testDescription: "autocomplete: that the part names, for its section",
    make: { count in
      let fill = Autocomplete.field(.email, section: "a b").named(
        "Options autocomplete", fileID: site, line: 12)
      return Options(count: count) {
        Input(autocomplete: fill, aria: ARIA(label: "x"), fileID: site, line: UInt($0))
      }
    }, html: #"<input autocomplete="section-a b email" aria-label="x">"#),
]

/// Told in the words that one element alone has it in, at the first of them. What is written has the value in each.
@Test(arguments: handed) private func aMistakeInOneValueGivenToSeveralElementsIsToldOnce(
  handed: Handed
) throws {
  let alone = logged(handed.make(1))
  #expect(alone.count == 1, "\(alone)")
  let group = handed.make(3)
  #expect(logged(group) == alone)
  let refusals = group.check()
  #expect(refusals.count == 1, "\(refusals.map(\.withValue))")
  #expect(refusals.first?.path == "div > input:nth-of-type(1)")
  #expect(refusals.first?.rule == handed.make(1).check().first?.rule)
  #expect(
    group.render().html == "<div>" + String(repeating: handed.html, count: 3) + "</div>")
}

/// Each element has the id that such a swap needs, and what is told names the first.
@Test func aSwapThatLosesWhatTheOneHxKeepsIsToldOnceForAllItIsGivenTo() {
  let hx = Hx(preserve: true)
  let rows = Div(
    children: (0..<3).map { index in
      P(
        id: "row-\(index)", hx: hx.swappingOOB(.replace, fileID: site, line: 12), children: [],
        fileID: site, line: UInt(index))
    })
  #expect(rows.check().map(\.path) == ["div > p#row-0"])
  #expect(logged(rows).count == 1)
}

/// The words hold what was asked, so a question of each row's own is a mistake of each row's.
@Test func eachQuestionGivenToAnHxThatAsksAlreadyIsToldOfItsOwn() {
  let hx = Hx(confirm: "Really?")
  let rows = Div(
    children: (0..<3).map { index in
      P(hx: hx.confirming("Delete \(index)?", fileID: site, line: 12), children: [])
    })
  #expect(told(rows).count == 3)
  #expect(logged(rows).count == 3)
}

/// Given in one call at one line, each is a mistake of its own.
@Test func twoValuesOfEqualWordsAreTwoMistakes() {
  let spans = Div(
    class: ["a b", "a b"],
    children: [
      Span(class: ["a b"], children: [], fileID: site, line: 3),
      Span(class: ["a b"], children: [], fileID: site, line: 3),
    ], fileID: site, line: 3)
  #expect(
    spans.check().map(\.path) == [
      "div", "div", "div > span:nth-of-type(1)", "div > span:nth-of-type(2)",
    ])
  #expect(logged(spans).count == 4)
  let hx = Div(
    hx: Hx(trigger: [
      .every(.zero, fileID: site, line: 3), .every(.zero, fileID: site, line: 3),
    ]), children: [])
  #expect(told(hx).count == 2)
  #expect(logged(hx).count == 2)
}

private struct Row: FlowPart {
  let title: Words

  var content: [any Flow] {
    let title = title.named("Row title", fileID: site, line: 21)
    return [P(title: title, children: [title], fileID: "Kit/Row.swift", line: 5)]
  }
}

/// A part called for each row at one line names a value for each. In the element it gives the value to twice, it is one.
@Test func eachRowWithABlankTitleIsToldWithItsOwnPath() {
  let blank: Words = ""
  let rows = Div(children: (0..<3).map { _ in Row(title: blank) })
  #expect(
    rows.check().map(\.path) == [
      "div > p:nth-of-type(1)", "div > p:nth-of-type(2)", "div > p:nth-of-type(3)",
    ])
  #expect(logged(rows).count == 3)
}

/// The nodes of a part are freed as the render goes on, and what is made next may stand where they stood in memory.
@Test func aMistakeOfEachOfManyRowsIsTold() {
  let rows = Div(children: (0..<2_000).map { _ in Row(title: "") })
  #expect(logged(rows).count == 2_000)
  #expect(told(rows).count == 2_000)
}

/// A literal has no line of its own, so elements at lines of their own tell it each at theirs.
@Test func aLiteralGivenToElementsAtTwoLinesIsToldAtEach() {
  let tone: Class = "a b"
  let hx = Hx(preserve: true)
  let page = Div(children: [
    P(class: [tone], hx: hx, children: [], fileID: site, line: 3),
    P(class: [tone], hx: hx, children: [], fileID: site, line: 4),
  ])
  #expect(page.check().map(\.line) == [3, 3, 4, 4])
  #expect(page.render().refusals.map(\.line) == [3, 3, 4, 4])
}

@Test func anElementThatStandsTwiceInAPageIsToldOnce() {
  let badge = Span(class: ["a b"], children: [], fileID: site, line: 3)
  let page = Div(children: [badge, badge])
  #expect(page.check().map(\.path) == ["div > span:nth-of-type(1)"])
  #expect(logged(page).count == 1)
}

// An id made of a page's (39).

private let idRule =
  ": an id is one token, not empty and without whitespace; write it as one word such as \"email-field\"; an id made of a row's key is (\"row-\" as ID).extended(byKey: key)"

private func named(_ id: ID, _ name: String = "Plan id", line: UInt = 12) -> ID {
  id.named(name, fileID: site, line: line)
}

/// A dialog whose title and body have ids made of its own.
private func dialog(_ id: ID) -> Div {
  let title = id.extended(by: "-title", fileID: "Kit/Dialog.swift", line: 3)
  let body = id.extended(by: "-body", fileID: "Kit/Dialog.swift", line: 4)
  return Div(
    id: id, role: .dialog,
    aria: ARIA(describedby: [body], labelledby: [title], fileID: "Kit/Dialog.swift", line: 5),
    children: [
      H2(id: title, children: ["Plan"], fileID: "Kit/Dialog.swift", line: 6),
      P(id: body, children: ["Body"], fileID: "Kit/Dialog.swift", line: 7),
    ], fileID: "Kit/Dialog.swift", line: 8)
}

@Test func aRefusedIDIsToldOnceForAllTheIDsMadeOfIt() {
  let page = dialog(named("a b"))
  #expect(told(page) == [#"Pages/Plan.swift:12: div#a b: Plan id: ID "a b""# + idRule])
  #expect(logged(page) == [#"Pages/Plan.swift:12: Plan id: ID "a b""# + idRule])
  #expect(
    page.render().html
      == #"<div id="a b" role="dialog" aria-describedby="a b-body" aria-labelledby="a b-title"><h2 id="a b-title">Plan</h2><p id="a b-body">Body</p></div>"#
  )
}

/// Each option's id is made of the page's one and named again, and stands on its Input and its Label.
@Test func anIDMadeOfARefusedOneAndNamedAgainIsToldUnderThePagesNameAlone() {
  let name = named("a b", "Plans name")
  let page = Div(
    children: (0..<3).map { index in
      let id = named(
        name.extended(by: "-\(index)", fileID: "Kit/Plans.swift", line: 3), "Plans option",
        line: 13)
      return P(children: [
        Input(name: FormName(name), type: .radio, id: id, fileID: "Kit/Plans.swift", line: 4),
        Label(for: id, children: ["Plan"], fileID: "Kit/Plans.swift", line: 5),
      ])
    })
  #expect(
    told(page) == [
      #"Pages/Plan.swift:12: div > p:nth-of-type(1) > input#a b-0: Plans name: ID "a b""# + idRule
    ])
  #expect(logged(page).count == 1)
}

/// Decision 69's refusal, of an id that is no name in CSS, which the element's init alone can tell.
@Test func anIDMadeOfANamedOneKeepsItsNameForWhatAnElementAloneRefuses() {
  func toast(_ id: ID) -> [String] {
    told(
      Div(
        id: id, hx: Hx(preserve: true), children: [], fileID: "Kit/Toast.swift", line: 1))
  }
  let page = named("2026", "Toast id")
  let ofThePage = toast(page.extended(by: "-box"))
  #expect(ofThePage.count == 1)
  #expect(
    ofThePage.first?.hasPrefix(
      #"Pages/Plan.swift:12: div#2026-box: Toast id: ID "2026-box" stands beside "#) == true,
    "\(ofThePage)")
  let renamed = toast(named(page.extended(by: "-box"), "Toast box", line: 13))
  #expect(renamed.count == 1)
  #expect(
    renamed.first?.hasPrefix(
      #"Pages/Plan.swift:13: div#2026-box: Toast box: ID "2026-box" stands beside "#) == true,
    "\(renamed)")
  // The kit's suffix is at fault here, and the page's id is a name in CSS.
  let ofTheKit = toast(named("toast").extended(by: ".box"))
  #expect(ofTheKit.count == 1)
  #expect(
    ofTheKit.first?.hasPrefix(#"Kit/Toast.swift:1: div#toast.box: Div's id "toast.box" "#) == true,
    "\(ofTheKit)")
}

private func field(_ id: ID) -> [String] {
  told(P(id: id, children: [], fileID: "Kit/Field.swift", line: 30))
}

@Test func theFaultOfAKitsSuffixIsToldAtTheKitsLineAndNotUnderThePagesName() {
  let help = named("email").extended(by: " help", fileID: "Kit/Field.swift", line: 9)
  let want = [#"Kit/Field.swift:9: p#email help: ID " help""# + idRule]
  #expect(field(help) == want)
  #expect(field(named(help, "Field help")) == want)
}

@Test func aRefusedPartAndItsWholeAreToldAsOne() {
  let ofAnUnnamed = ("a b" as ID).extended(by: "-help", fileID: "Kit/Field.swift", line: 9)
  #expect(field(ofAnUnnamed) == [#"Kit/Field.swift:9: p#a b-help: ID "a b""# + idRule])
  #expect(
    field(named(ofAnUnnamed, "Field help")) == [
      #"Pages/Plan.swift:12: p#a b-help: Field help: ID "a b-help""# + idRule
    ])
  // The whole is one token here, so what is told is the part, under the whole's name.
  #expect(
    field(named(("" as ID).extended(by: "-help"), "Field help")) == [
      #"Pages/Plan.swift:12: p#-help: Field help: ID """# + idRule
    ])
  // Two mistakes, of the page's and of the kit's.
  let both = named("a b").extended(by: " x", fileID: "Kit/Field.swift", line: 9)
  #expect(
    field(both) == [
      #"Pages/Plan.swift:12: p#a b x: Plan id: ID "a b""# + idRule,
      #"Kit/Field.swift:9: p#a b x: ID " x""# + idRule,
    ])
}

/// What is no name in CSS beside `preserve:` is the refused part's fault too, and is told by it.
@Test func anIDMadeOfARefusedOneIsNotRefusedAgainBesidePreserve() {
  let id = named("").extended(by: "7")
  let page = Div(id: id, hx: Hx(preserve: true), children: [])
  #expect(told(page) == [#"Pages/Plan.swift:12: div#7: Plan id: ID """# + idRule])
  #expect(page.render().html == #"<div id="7"></div>"#)
}

// A name made of an id (43).

@Test func aFormNameOfARefusedIDTellsTheIDsRefusal() {
  let blank = named("")
  func input(_ id: ID) -> Input {
    Input(name: FormName(id), id: id, aria: ARIA(label: "x"), fileID: site, line: 3)
  }
  #expect(told(input(blank)) == [#"Pages/Plan.swift:12: input#: Plan id: ID """# + idRule])
  #expect(logged(input("")) == [#"Pages/Plan.swift:3: ID """# + idRule])
  let alone = Input(name: FormName(blank), aria: ARIA(label: "x"), fileID: site, line: 3)
  #expect(told(alone) == [#"Pages/Plan.swift:12: input: Plan id: ID """# + idRule])
  #expect(alone.render().html == #"<input name="" aria-label="x">"#)
}

@Test func aFormNameKeepsTheNameOfItsID() {
  let input = Input(
    name: FormName(named("isindex")), aria: ARIA(label: "x"), fileID: site, line: 3)
  #expect(
    told(input) == [
      #"Pages/Plan.swift:12: input: Plan id: FormName "isindex": a form control's name is not empty and not isindex; write the name its form submits, such as "email""#
    ])
}

/// A name may hold a space (43), so a page whose name alone is made of such an id is not refused.
@Test func aFormNameOfAnIDWithASpaceIsTaken() {
  let input = Input(name: FormName(named("first name")), aria: ARIA(label: "x"))
  #expect(told(input) == [])
}

// Words made of words (42).

@Test func blankWordsThatHaveANameAreToldOnceWithTheWordsMadeOfThem() {
  let title = ("" as Words).named("Page title", fileID: site, line: 12)
  let page = Document(
    lang: "en", head: Head(title: "\(title) - Acme"), body: Body(children: [H1(children: [title])]))
  let want =
    #"Page title: Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#
  #expect(told(page) == ["Pages/Plan.swift:12: head: \(want)"])
  #expect(logged(page) == ["Pages/Plan.swift:12: \(want)"])
  // Beside it, blank words with no name are a second mistake.
  let other: Words = ""
  #expect(told(P(title: "\(title)\(other) - Acme", children: [], fileID: site, line: 3)).count == 2)
}

// KitRefusal(refusing:) (48).

@Test func aKitRefusalOfAValueThatAnElementTellsAddsNothing() {
  let id = named("a b")
  let tone = ("a b" as Class).named("Card class", fileID: site, line: 12)
  let hx = Hx(params: .not([]), fileID: site, line: 12)
  let attribute = Attribute(name: "xData", value: "a", fileID: site, line: 12)
  let fill = Autocomplete.field(.email, section: "a b").named(
    "Card autocomplete", fileID: site, line: 12)
  let pairs: [(any Phrasing, KitRefusal)] = [
    (Span(id: id, children: []), KitRefusal(refusing: id)),
    (Span(class: [tone], children: []), KitRefusal(refusing: tone)),
    (Span(hx: hx, children: []), KitRefusal(refusing: hx)),
    (Span(attributes: [attribute], children: []), KitRefusal(refusing: attribute)),
    (Input(autocomplete: fill, aria: ARIA(label: "x")), KitRefusal(refusing: fill)),
  ]
  for (element, refusal) in pairs {
    for children in [[element, refusal], [refusal, element]] {
      let node = Div(children: children)
      #expect(told(node).count == 1, "\(told(node))")
      #expect(logged(node).count == 1, "\(logged(node))")
    }
  }
}

private struct Loose: PhrasingPart {
  let id: ID

  var content: [any Phrasing] {
    [KitRefusal(refusing: id), Span(id: id, children: [])]
  }
}

/// In no element it has no path, so the element that takes the value tells it.
@Test func aKitRefusalInNoElementLeavesTheValueToTheElementThatTakesIt() {
  #expect(Loose(id: named("a b")).check().map(\.path) == ["span#a b"])
}

/// Decision 31.
@Test func eachValueIsAReferenceOrATextAndOne() {
  #expect(MemoryLayout<Hx>.size == 8)
  #expect(MemoryLayout<ARIA>.size == 8)
  #expect(MemoryLayout<Autocomplete>.size == 8)
  for size in [
    MemoryLayout<ID>.size, MemoryLayout<Class>.size, MemoryLayout<LanguageTag>.size,
    MemoryLayout<FormName>.size, MemoryLayout<URLValue>.size,
  ] {
    #expect(size == MemoryLayout<String>.size + 8)
  }
}
