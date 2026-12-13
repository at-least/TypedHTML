import Testing
import TypedHTML

// Decision 48: a kit names a value with its own parameter's name and the line it passes on; the element taking it
// refuses it there (decision 53).

@Test func blankWordsAKitNamesAreRefusedNamingItsParameter() {
  let skipLabel: Words = ""
  let link = A(
    href: "#main",
    children: [skipLabel.named("GlobalNav skipLabel", fileID: "Pages/Home.swift", line: 12)])
  expectRefusal(
    link, line: 12, holding: #"GlobalNav skipLabel: Words "" are empty or whitespace: "#,
    fileID: "Pages/Home.swift")
}

@Test func anIDAKitNamesIsRefusedNamingItsParameter() {
  let id: ID = "two words"
  let div = Div(id: id.named("Field id", fileID: "Pages/Home.swift", line: 12))
  expectRefusal(div, line: 12, holding: #"Field id: ID "two words""#, fileID: "Pages/Home.swift")
  #expect(div.render().html == #"<div id="two words"></div>"#)
}

@Test func aClassAKitNamesIsRefusedNamingItsParameter() {
  let wide: Class = "a b"
  let div = Div(class: [wide.named("Card class", fileID: "Pages/Home.swift", line: 12)])
  expectRefusal(div, line: 12, holding: #"Card class: Class "a b""#, fileID: "Pages/Home.swift")
}

@Test func aFormNameAKitNamesIsRefusedNamingItsParameter() {
  let name: FormName = ""
  let input = Input(name: name.named("Field name", fileID: "Pages/Home.swift", line: 12))
  expectRefusal(input, line: 12, holding: #"Field name: FormName """#, fileID: "Pages/Home.swift")
}

@Test func aLanguageTagAKitNamesIsRefusedNamingItsParameter() {
  let language: LanguageTag = "en_US"
  let p = P(
    lang: language.named("Page language", fileID: "Pages/Home.swift", line: 12), children: [])
  expectRefusal(
    p, line: 12, holding: #"Page language: LanguageTag "en_US""#, fileID: "Pages/Home.swift")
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
