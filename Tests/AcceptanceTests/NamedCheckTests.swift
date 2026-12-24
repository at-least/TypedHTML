import Testing
import TypedHTML

// Decision 48: a kit names a value with its own parameter's name and the line it passes on; the element taking it
// refuses it there (decision 53).

@Test func blankWordsAKitNamesAreRefusedNamingItsParameter() {
  let skipLabel: Words = ""
  let link = A(
    href: "#main",
    children: [skipLabel.named("GlobalNav skipLabel", fileID: "Pages/Home.swift", line: 12)])
  #expect(
    missingRefusal(
      link, line: 12, holding: #"GlobalNav skipLabel: Words "" are empty or whitespace: "#,
      fileID: "Pages/Home.swift") == nil)
}

@Test func anIDAKitNamesIsRefusedNamingItsParameter() {
  let id: ID = "two words"
  let div = Div(id: id.named("Field id", fileID: "Pages/Home.swift", line: 12))
  #expect(
    missingRefusal(div, line: 12, holding: #"Field id: ID "two words""#, fileID: "Pages/Home.swift")
      == nil)
  #expect(div.render().html == #"<div id="two words"></div>"#)
}

@Test func aClassAKitNamesIsRefusedNamingItsParameter() {
  let wide: Class = "a b"
  let div = Div(class: [wide.named("Card class", fileID: "Pages/Home.swift", line: 12)])
  #expect(
    missingRefusal(div, line: 12, holding: #"Card class: Class "a b""#, fileID: "Pages/Home.swift")
      == nil)
}

@Test func aFormNameAKitNamesIsRefusedNamingItsParameter() {
  let name: FormName = ""
  let input = Input(name: name.named("Field name", fileID: "Pages/Home.swift", line: 12))
  #expect(
    missingRefusal(
      input, line: 12, holding: #"Field name: FormName """#, fileID: "Pages/Home.swift") == nil)
}

@Test func aLanguageTagAKitNamesIsRefusedNamingItsParameter() {
  let language: LanguageTag = "en_US"
  let p = P(
    lang: language.named("Page language", fileID: "Pages/Home.swift", line: 12), children: [])
  #expect(
    missingRefusal(
      p, line: 12, holding: #"Page language: LanguageTag "en_US""#, fileID: "Pages/Home.swift")
      == nil)
}

@Test func valuesAKitNamesThatHoldAreNotRefused() {
  let words: Words = "Skip to content"
  let id: ID = "main"
  let wide: Class = "wide"
  let name: FormName = "email"
  let language: LanguageTag = "zh-Hant-TW"
  let form = Form(
    id: id.named("Field id"), class: [wide.named("Card class")],
    lang: language.named("Page language"),
    children: [
      Label(children: [words.named("GlobalNav skipLabel")]),
      Input(name: name.named("Field name")),
    ])
  #expect(form.check() == [])
}

/// A value a part takes and writes into no element is refused where the part stands, by name.
private struct Sidebar: FlowPart {
  let openLabel: Words

  var content: [any Flow] {
    let label = openLabel.named("Sidebar openLabel", fileID: "Kit/Sidebar.swift", line: 9)
    return [Div(children: [KitRefusal(refusing: label, fileID: "Kit/Sidebar.swift", line: 9)])]
  }
}

@Test func aValueWrittenIntoNoElementIsRefusedByKitRefusal() {
  let blank: Words = ""
  let page = Sidebar(openLabel: blank)
  #expect(page.render().html == "<div></div>")
  #expect(
    page.check().map(\.withValue) == [
      #"Kit/Sidebar.swift:9: div: Sidebar openLabel: Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#
    ])
  #expect(page.render().refusals.count == 1)
  #expect(Sidebar(openLabel: "Menu").check() == [])
}

@Test func anAltWrittenIntoNoElementIsRefusedByKitRefusal() {
  let blank: Words = ""
  let alt = Alt.text(blank).named("Card photo", fileID: "Kit/Card.swift", line: 7)
  let page = Div(children: [KitRefusal(refusing: alt, fileID: "Kit/Card.swift", line: 7)])
  #expect(
    page.check().map(\.withValue) == [
      #"Kit/Card.swift:7: div: Card photo: Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#
    ])
  #expect(Div(children: [KitRefusal(refusing: Alt.decorative)]).check() == [])
}

@Test func anHxWrittenIntoNoElementIsRefusedByKitRefusal() {
  let hx = Hx(target: .inherit, fileID: "Kit/Options.swift", line: 11)
  let page = Div(children: [KitRefusal(refusing: hx, fileID: "Kit/Options.swift", line: 11)])
  #expect(
    page.check().map(\.withValue) == [
      "Kit/Options.swift:11: div: Hx: .inherit names what an ancestor's list names, so it stands only in include, indicator or disabledElt"
    ])
  #expect(Div(children: [KitRefusal(refusing: Hx(request: .get("/items")))]).check() == [])
}

@Test func ariaCommandAndAttributesWrittenIntoNoElementAreRefusedByKitRefusal() {
  let aria = ARIA(label: "", fileID: "Kit/Part.swift", line: 5)
  let command = ButtonCommand.custom("bad")
  let attribute = Attribute(name: "Bad", value: nil, fileID: "Kit/Part.swift", line: 7)
  let data = DataAttribute(name: "Bad", value: "x", fileID: "Kit/Part.swift", line: 8)
  let page = Div(children: [
    KitRefusal(refusing: aria),
    KitRefusal(refusing: command, fileID: "Kit/Part.swift", line: 6),
    KitRefusal(refusing: attribute),
    KitRefusal(refusing: data),
  ])
  #expect(
    page.check().map(\.withValue) == [
      #"Kit/Part.swift:5: div: Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
      #"Kit/Part.swift:6: div: ButtonCommand.custom("bad"): a custom command begins with "--", as in "--save-draft", and holds no whitespace"#,
      #"Kit/Part.swift:7: div: Attribute name "Bad": the HTML parser lowers a name (and gives SVG's its capitals back) and reads this one as "bad", which TypedHTML knows as no attribute's: look its spelling up, and write it so only where that is the name, as of one that a script of the page reads; a name of SVG's in two words has a spelling of its own, with a "-" as stroke-width or in one word as pathlength"#,
      #"Kit/Part.swift:8: div: DataAttribute name "Bad": give the part after data-, in lowercase ASCII letters, digits, "-", "_" or ".""#,
    ])
  let clean = Div(children: [
    KitRefusal(refusing: ARIA(label: "Menu")),
    KitRefusal(refusing: ButtonCommand.showModal),
    KitRefusal(refusing: Attribute(name: "hx-ext", value: "sse")),
    KitRefusal(refusing: DataAttribute(name: "job", value: "1")),
  ])
  #expect(clean.check() == [])
}
