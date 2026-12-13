import Testing
import TypedHTML

// Decision 53: a page holding every kind of refusal, as data can hold, is written and checked, and the process goes
// on.

private struct Thread: FlowPart {
  var content: [any Flow] { [Div(children: [Thread()])] }
}

private struct Card: FlowPart {
  let title: Words

  var content: [any Flow] {
    [
      KitRefusal("Card: a card holds one heading: give it one title"),
      H2(children: [title.named("Card title", fileID: "Pages/Home.swift", line: 7)]),
    ]
  }
}

private func page(_ blank: Words, _ slug: String, _ number: Double) -> Document {
  Document(
    lang: "not a tag",
    head: Head(title: blank),
    body: Body(children: [
      Div(
        id: "album-\(slug)", class: ["two words"], title: blank, aria: ARIA(label: blank),
        hx: Hx(request: .get("/albums"), confirm: blank, params: .only([])),
        dataset: [DataAttribute(name: "Wide", value: blank)],
        attributes: [
          Attribute(name: "on click", value: "x"), Attribute(name: "onclick", value: "x"),
        ],
        children: [blank]),
      Img(alt: .text(blank), src: "/a.png"),
      Input(name: "", id: "\(slug)"),
      SVG(width: .number(number), children: [Rect(width: number, height: .infinity)]),
      Card(title: blank),
      Thread(),
    ]))
}

@Test(.timeLimit(.minutes(1))) func aPageHoldingEveryRefusalIsWrittenAndChecked() {
  let refused = page("", "a b", .nan)
  let html = refused.render()
  #expect(html.hasPrefix("<!DOCTYPE html>"))
  #expect(html.hasSuffix("</body></html>"))
  #expect(!html.contains("on click") && !html.contains("onclick") && !html.contains("data-Wide"))
  let found = refused.check().map(\.description)
  for text in [
    "LanguageTag \"not a tag\"", "Words \"\" are empty or whitespace", "ID \"album-a b\"",
    "Class \"two words\"", "Hx confirm: Words \"\"", "Hx params: .only([])",
    "DataAttribute name \"Wide\"",
    "Attribute name \"on click\"", "onclick", "FormName \"\"", "SVG width nan", "Rect height inf",
    "Pages/Home.swift:7: ", "Card title: Words \"\"", "Card: a card holds one heading",
  ] {
    #expect(found.contains { $0.contains(text) }, "no refusal holding \(text) in \(found)")
  }
}

@Test(.timeLimit(.minutes(1))) func aPartThatContainsItselfIsWrittenToTheCapAndRefused() {
  // The Div, then a Thread and its div a level each: 65 divs to the cap.
  let html = Div(children: [Thread()]).render()
  #expect(html == String(repeating: "<div>", count: 65) + String(repeating: "</div>", count: 65))
  let found = Div(children: [Thread()]).check().map(\.description)
  #expect(found.count == 1 && found[0].contains("Thread contains itself"), "check() found \(found)")
}
