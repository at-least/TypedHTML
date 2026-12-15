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
  let rendered = refused.render()
  let html = rendered.html
  #expect(html.hasPrefix("<!DOCTYPE html>"))
  #expect(html.hasSuffix("</body></html>"))
  #expect(!html.contains("on click"))
  #expect(!html.contains("onclick"))
  #expect(!html.contains("data-Wide"))
  let found = refused.check().map(\.withValue)
  for text in [
    "LanguageTag \"not a tag\"", "Words \"\" are empty or whitespace", "ID \"album-a b\"",
    "Class \"two words\"", "Hx confirm: Words \"\"", "Hx params: .only([])",
    "DataAttribute name \"Wide\"",
    "Attribute name \"on click\"", "onclick", "FormName \"\"", "SVG width nan", "Rect height inf",
    "Pages/Home.swift:7: ", "Card title: Words \"\"", "Card: a card holds one heading",
  ] {
    #expect(found.contains { $0.contains(text) }, "no refusal holding \(text) in \(found)")
  }
  // The render returns each init's refusal, at its line, which a site logs, the value left out (decision 61); the
  // check returns them with their paths.
  let logged = rendered.refusals.map(\.description)
  for text in [
    "Words are empty or whitespace", "ID: an id is one token", "Hx confirm: Words are empty",
    "Pages/Home.swift:7: Card title: Words are empty", "Card: a card holds one heading",
    "Rect height: give a finite number",
    "Thread:0: nested deeper than 128 elements and parts",
  ] {
    #expect(logged.contains { $0.contains(text) }, "no refusal holding \(text) in \(logged)")
  }
}

@Test func aPageWithNothingRefusedRendersNoRefusal() {
  let page = Document(
    lang: "en", head: Head(title: "Albums"),
    body: Body(children: [Div(id: "album-a", class: ["wide"], children: ["Albums"])]))
  #expect(page.render().refusals == [])
}

@Test(.timeLimit(.minutes(1))) func aPartThatContainsItselfIsWrittenToTheCapAndRefused() {
  // The Div, then a Thread and its div a level each: 65 divs to the cap.
  let html = Div(children: [Thread()]).render().html
  #expect(html == String(repeating: "<div>", count: 65) + String(repeating: "</div>", count: 65))
  let found = Div(children: [Thread()]).check().map(\.withValue)
  #expect(found.count == 1, "check() found \(found)")
  #expect(found.first?.contains("Thread contains itself") == true, "check() found \(found)")
}
