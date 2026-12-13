import Testing
import TypedHTML

// Decisions 42 and 43.

@Test func wordsAreTextWrittenEscaped() {
  let label: Words = "Save & \("close")"
  #expect(Button(children: [label]).render() == "<button>Save &amp; close</button>")
}

@Test func wordsInterpolateWordsAsTheirText() {
  let title: Words = "Jobs"
  let wordmark: Words = "Acme"
  let page: Words = "\(title) - \(wordmark)"
  #expect(
    Head(title: page).render() == #"<head><meta charset="utf-8"><title>Jobs - Acme</title></head>"#)
}

// Decision 52.
@Test func textMadeAtRunTimeIsWordsOrTheWordsThatStandIn() {
  let rows = ["Abbey Road", "", " \n"]
  let titles = rows.map { Head(title: Words($0) ?? "Untitled").render() }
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
  #expect(Button(children: [label]).render() == "<button>Page 3 of many</button>")
}

@Test func wordsAreADataAttributesValue() {
  let label: Words = "Status"
  let html = Td(dataset: [DataAttribute(name: "label", value: label)], children: []).render()
  #expect(html == #"<td data-label="Status"></td>"#)
}

@Test func aDataAttributesLiteralValueMayBeEmpty() {
  #expect(
    Div(dataset: [DataAttribute(name: "stack", value: "")], children: []).render()
      == #"<div data-stack=""></div>"#)
}

@Test func wordsNameWhatTheSpecificationsGiveAName() {
  let html = Img(
    alt: .text("A <cat>"), src: "/cat.png", title: "Tabby",
    aria: ARIA(label: "Cat", roledescription: "photo")
  ).render()
  #expect(
    html
      == #"<img alt="A <cat>" src="/cat.png" title="Tabby" aria-label="Cat" aria-roledescription="photo">"#
  )
}

@Test func aFormNameIsTheNameAnIDSpells() {
  let email: ID = "email"
  let html = Input(name: FormName(email), id: email).render()
  #expect(html == #"<input name="email" id="email">"#)
}

@Test func aFormNameMayHoldWhatAnIDMayNot() {
  #expect(Input(name: "user[first name]").render() == #"<input name="user[first name]">"#)
}

@Test func emptyWordsInARIATrap() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let label: Words = ""
    _ = ARIA(label: label)
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains(#"Words "" are empty or whitespace"#), "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func aWhitespaceTitleTraps() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let title: Words = " \n"
    _ = Div(title: title)
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains("Words \" \\n\" are empty or whitespace"), "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func anEmptyAltTextTraps() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let alt: Words = ""
    _ = Img(alt: .text(alt), src: "/cat.png")
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains("are empty or whitespace"), "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func anEmptyDocumentTitleTraps() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let title: Words = ""
    _ = Head(title: title)
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains("are empty or whitespace"), "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func emptyWordsAsAChildTrap() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let label: Words = ""
    _ = Button(children: [label])
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains("are empty or whitespace"), "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func anEmptySVGTitleTraps() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let title: Words = ""
    _ = SVGTitle(text: title)
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains("are empty or whitespace"), "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func anEmptyFormNameTraps() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let name: FormName = ""
    _ = Input(name: name)
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains(#"FormName "": a form control's name is"#), "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func theFormNameIsindexTraps() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let name: FormName = "isindex"
    _ = Select(name: name, options: [])
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains(#"FormName "isindex""#), "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func emptyWordsInsideWordsTrap() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let title: Words = ""
    let page: Words = "\(title) - Acme"
    _ = Head(title: page)
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(
    stderr.contains(#"Words " - Acme" hold Words that are empty or whitespace"#),
    "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func emptyWordsAsADataAttributesValueTrap() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let label: Words = " "
    _ = DataAttribute(name: "label", value: label)
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains(#"Words " " are empty or whitespace"#), "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}

@Test func emptyWordsTwoInterpolationsDownTrap() async {
  let expectLine = #line + 1
  let result = await #expect(
    processExitsWith: .failure, observing: [\.standardErrorContent]
  ) {
    let title: Words = ""
    let inner: Words = "\(title) Jobs"
    let page: Words = "\(inner) - Acme"
    _ = Head(title: page)
  }
  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(
    stderr.contains(#"Words " Jobs - Acme" hold Words that are empty or whitespace"#),
    "stderr: \(stderr)")
  #expect(stderr.contains("AcceptanceTests/NameTests.swift:\(expectLine): "), "stderr: \(stderr)")
}
