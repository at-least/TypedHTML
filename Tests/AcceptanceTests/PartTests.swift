import Testing
import TypedHTML

// Decision 9.

private struct Field: FlowPart {
  let id: ID
  let label: Words
  let help: String

  var content: [any Flow] {
    let helpID = id.extended(by: "-help")
    return [
      Label(for: id, children: [label], fileID: "Kit/Field.swift", line: 7),
      Input(
        name: FormName(id), type: .text, id: id, aria: ARIA(describedby: [helpID]),
        fileID: "Kit/Field.swift", line: 8),
      P(id: helpID, children: [help], fileID: "Kit/Field.swift", line: 9),
    ]
  }
}

private struct Pill: PhrasingPart {
  let label: String
  let href: URLValue?

  var content: [any Phrasing] {
    if let href {
      return [A(href: href, children: [label])]
    }
    return [Button(type: .button, children: [label])]
  }
}

@Test func aPartWritesSiblingsOfDifferentElementsInOrder() {
  #expect(
    Field(id: "email", label: "email", help: "We write once a month.").render().html
      == #"<label for="email">email</label><input name="email" type="text" id="email" aria-describedby="email-help"><p id="email-help">We write once a month.</p>"#
  )
}

@Test func thePageCheckSeesInsideAPartOfSiblings() {
  let page = Document(
    lang: "en", head: Head(title: "Join"),
    body: Body(children: [
      Field(id: "email", label: "email", help: "Once a month."),
      Field(id: "email", label: "email", help: "Twice."),
    ]))
  #expect(
    page.check().map(\.description) == [
      "Kit/Field.swift:8: body > input:nth-of-type(2): id \"email\" written twice: give each element an id of its own, or build it from what makes the element unique",
      "Kit/Field.swift:9: body > p:nth-of-type(2): id \"email-help\" written twice: give each element an id of its own, or build it from what makes the element unique",
    ])
}

@Test func aReferenceIntoAPartFindsItsID() {
  let page = Document(
    lang: "en", head: Head(title: "Join"),
    body: Body(children: [
      Field(id: "email", label: "email", help: "Once a month."),
      P(aria: ARIA(describedby: ["email-help"]), children: ["See above."]),
    ]))
  #expect(page.check().isEmpty)
}

@Test func aPartChoosesItsElementAtRunTime() {
  #expect(
    P(children: [Pill(label: "Buy", href: "/buy"), Pill(label: "Wait", href: nil)]).render().html
      == #"<p><a href="/buy">Buy</a><button type="button">Wait</button></p>"#)
}
