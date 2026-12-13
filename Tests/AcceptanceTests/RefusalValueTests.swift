import Testing
import TypedHTML

// Decision 61: a refusal's description, which a server logs, holds no value a page's data gave; `value` holds it, and
// `withValue` writes it in place.

private let secret = "secret@example.com"

/// Each refusal the library makes that names a value, the value planted as a row of data would give it.
private func plantedRefusals(_ secret: String) -> [(node: any Node, value: String)] {
  let blank = Words(secret.filter(\.isWhitespace)) ?? ""
  let spaced = "\(secret) x"
  let loneID = "#secret-example-com"
  return [
    (Div(title: "\(Words(secret) ?? "x") \(blank)", children: []), secret + " "),
    (Div(id: "\(spaced)", children: []), spaced),
    (Div(class: ["secret@example.com x"], children: []), "secret@example.com x"),
    (Div(lang: "\(spaced)", children: []), spaced),
    (Div(hx: Hx(target: .closest("\(secret.filter(\.isWhitespace))  ")), children: []), "  "),
    (Div(hx: Hx(target: .css("closest \(secret)")), children: []), "closest \(secret)"),
    (Div(hx: Hx(target: .css("\(loneID)")), children: []), loneID),
    (Div(hx: Hx(trigger: [HxTrigger(.custom(spaced))]), children: []), spaced),
    (Button(command: .custom(secret), children: ["Run"]), secret),
    (
      Div(hx: Hx(confirm: "Sure?").confirming(Words(secret) ?? "x"), children: []),
      secret
    ),
    (Div(hx: Hx(trigger: [.every(.zero)]), children: []), "\(Duration.zero)"),
    (
      Div(hx: Hx(trigger: [HxTrigger(.click, delay: .milliseconds(-12_345))]), children: []),
      "\(Duration.milliseconds(-12_345))"
    ),
    (Div(id: "log", hx: Hx(swapOOB: .bySelector(.beforeend, "\(loneID)")), children: []), loneID),
    (SVG(children: [Rect(width: .nan, height: 1)]), "nan"),
    (Input(name: "\(secret.filter(\.isWhitespace))", id: "name"), ""),
    (
      Div(children: [Div(id: "\(secret)", children: []), Div(id: "\(secret)", children: [])]),
      secret
    ),
    (Label(for: "\(secret)", children: [Input(name: "email", id: "email")]), secret),
    (
      Div(children: [
        KitRefusal("Card title", value: secret, rule: "longer than a card shows: shorten it")
      ]),
      secret
    ),
  ]
}

/// The links a document's check judges, as the ids they name are those of the whole page.
private func plantedLinks(_ secret: String) -> [(node: any Node, value: String)] {
  [
    (
      Document(
        lang: "en", head: Head(title: "Links"),
        body: Body(children: [Div(aria: ARIA(controls: ["\(secret)"]), children: [])])),
      secret
    ),
    (
      Document(
        lang: "en", head: Head(title: "Links"),
        body: Body(children: [A(href: URLValue("#\(secret)"), children: ["Top"])])),
      "#\(secret)"
    ),
  ]
}

@Test func aRefusalsLoggedTextHoldsNoValueFromThePage() {
  for (node, value) in plantedRefusals(secret) + plantedLinks(secret) {
    let refusals = node.check() + node.render().refusals
    let naming = refusals.filter { $0.value == value }
    #expect(
      !naming.isEmpty,
      "no refusal of value \(value.debugDescription) in \(refusals.map(\.withValue))")
    for refusal in refusals where !value.isEmpty {
      #expect(
        !refusal.description.contains(value),
        "\(refusal.description) holds \(value.debugDescription)")
    }
    for refusal in naming {
      #expect(
        refusal.withValue.contains(value), "\(refusal.withValue) lacks \(value.debugDescription)")
    }
  }
}

@Test func aRefusalWritesItsValueInPlaceOnlyInItsFullText() {
  let line = #line + 1
  let refused = Div(id: "two words", children: []).render().refusals
  let site = "AcceptanceTests/RefusalValueTests.swift:\(line): "
  let rule =
    ": an id is one token, not empty and without whitespace; write it as one word such as \"email-field\""
  #expect(refused.map(\.description) == [site + "ID" + rule])
  #expect(refused.map(\.value) == ["two words"])
  #expect(refused.map(\.withValue) == [site + "ID \"two words\"" + rule])
}

@Test func aRefusalNamingNoValueHasNone() {
  let refused = Div(hx: Hx(params: .only([])), children: []).render().refusals
  #expect(refused.map(\.value) == [nil])
  #expect(refused.map(\.withValue) == refused.map(\.description))
}
