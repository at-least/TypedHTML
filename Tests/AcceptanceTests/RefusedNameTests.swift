import Testing
import TypedHTML

// Decision 42: a name that was given and refused is not refused again as missing.

private struct Named: CustomTestStringConvertible, Sendable {
  let testDescription: String
  /// The element whose name is read, with a label's or its own content in it.
  let make: @Sendable (any Phrasing) -> any Flow
}

private let site: StaticString = "Pages/Home.swift"

/// Each place that a name is read from.
private let places: [Named] = [
  Named(testDescription: "a link") { A(href: "/", children: [$0]) },
  Named(testDescription: "a button") { Button(children: [$0]) },
  Named(testDescription: "an element of a button") { Button(children: [Span(children: [$0])]) },
  Named(testDescription: "a list in a button") {
    Button(children: [[Span(children: [$0])]])
  },
  Named(testDescription: "a label around an input") { Label(children: [$0, Input()]) },
  Named(testDescription: "a label around a select") { Label(children: [$0, Select(options: [])]) },
  Named(testDescription: "a label around a textarea") {
    Label(children: [Textarea(text: ""), Span(children: [$0])])
  },
  Named(testDescription: "the label of an input's id") {
    P(children: [Label(for: "size", children: [$0]), Input(id: "size")])
  },
  Named(testDescription: "the label of a button's id") {
    P(children: [Label(for: "run", children: [$0]), Button(id: "run", children: [])])
  },
]

private func page(_ node: any Flow) -> Document {
  Document(lang: "en", head: Head(title: "Sizes"), body: Body(children: [node]))
}

@Test(arguments: places) private func aNameOfBlankWordsIsRefusedAsThatAlone(place: Named) {
  for blank in ["", " ", "\u{3000}"] as [Words] {
    let rules = page(place.make(blank)).check().map(\.rule)
    #expect(rules.count == 1, "\(rules)")
    #expect(rules.first?.hasPrefix("Words are empty or whitespace") == true, "\(rules)")
  }
}

@Test(arguments: places) private func aNameThatAKitRefusesIsRefusedAsThatAlone(place: Named) {
  let refusal = KitRefusal("Box label: is blank: give it, or write Box(ariaLabel:)")
  #expect(
    page(place.make(refusal)).check().map(\.rule) == [
      "Box label: is blank: give it, or write Box(ariaLabel:)"
    ])
  let named = ("" as Words).named("Box label", fileID: site, line: 7)
  #expect(page(place.make(KitRefusal(refusing: named))).check().map(\.line) == [7])
}

/// By an attribute, and by an image that stands for the name.
@Test func aNameOfBlankWordsInAnAttributeIsRefusedAsThatAlone() {
  let blank: Words = ""
  let named: [any Flow] = [
    Button(aria: ARIA(label: blank), children: []),
    Input(aria: ARIA(label: blank)),
    Input(title: blank),
    Label(aria: ARIA(label: blank), children: [Input()]),
    Button(children: [Img(alt: .text(blank), src: "/a.png")]),
    Button(children: [SVG(children: [SVGTitle(text: blank)])]),
    A(href: "/", children: [Img(alt: .text(" "), src: "/a.png")]),
  ]
  for node in named {
    let rules = page(node).check().map(\.rule)
    #expect(rules.count == 1, "\(rules)")
    #expect(rules.first?.hasPrefix("Words are empty or whitespace") == true, "\(rules)")
  }
}

/// A box of a kit's whose rule refuses a blank label, and which writes no label then.
private struct Box: FlowPart {
  let label: Words

  var content: [any Flow] {
    let words: any Phrasing =
      label.isBlank
      ? KitRefusal("Box label: is blank: a box named elsewhere is Box(ariaLabel:)") : label
    return [Label(children: [Input(type: .checkbox), words])]
  }
}

@Test func aKitThatRefusesALabelInItsPlaceNeedsNoOtherNameOnTheBox() {
  let box = Box(label: "")
  #expect(
    box.check().map(\.rule) == ["Box label: is blank: a box named elsewhere is Box(ariaLabel:)"])
  #expect(box.render().html == #"<label><input type="checkbox"></label>"#)
  #expect(Box(label: "Paid").check() == [])
}

/// A part whose content is words that stand in no element of its own, which no init takes.
private struct Bare: PhrasingPart {
  let words: Words

  var content: [any Phrasing] { [words, [words] as [Words]] }
}

private struct Beside: FlowPart {
  var content: [any Flow] {
    [
      Label(for: "size", children: []), Input(id: "size"),
      KitRefusal("Box: two boxes of one name: give each its own"),
    ]
  }
}

private struct Kept: CustomTestStringConvertible, Sendable {
  let testDescription: String
  let make: @Sendable () -> any Flow
  /// How many refusals stand beside that of the name.
  let others: Int
}

/// What is no name given and refused.
@Test(arguments: [
  Kept(testDescription: "a blank String", make: { Button(children: [" "]) }, others: 0),
  Kept(
    testDescription: "a blank String in a label", make: { Label(children: ["", Input()]) },
    others: 0),
  Kept(
    testDescription: "an image that is decorative",
    make: { Button(children: [Img(alt: .decorative, src: "/a.png")]) }, others: 0),
  Kept(
    testDescription: "blank words in no element, which nothing else tells of",
    make: { Button(children: [Bare(words: "")]) }, others: 0),
  Kept(
    testDescription: "a KitRefusal that refuses nothing",
    make: { Button(children: [KitRefusal(refusing: "Save" as Words)]) }, others: 0),
  Kept(testDescription: "a KitRefusal beside the label", make: { Beside() }, others: 1),
  Kept(
    testDescription: "a KitRefusal in what is hidden",
    make: { Button(children: [Span(hidden: true, children: [KitRefusal("Icon: no such one")])]) },
    others: 1),
  Kept(
    testDescription: "blank words in what is hidden",
    make: { Button(children: [Span(aria: ARIA(hidden: true), children: ["" as Words])]) },
    others: 1),
  Kept(
    testDescription: "a refused class", make: { Button(class: ["a b"], children: []) }, others: 1),
  Kept(
    testDescription: "a refused Hx", make: { Button(hx: Hx(params: .not([])), children: []) },
    others: 1),
  Kept(
    testDescription: "blank words that are no name",
    make: {
      Button(children: [Span(dataset: [DataAttribute(name: "a", value: "" as Words)], children: [])]
      )
    },
    others: 1),
])
private func anElementWithNoNameIsRefusedForThatBesideWhatIsNotAboutIt(kept: Kept) {
  let rules = page(kept.make()).check().map(\.rule)
  #expect(rules.count { $0.hasSuffix("with no accessible name") } == 1, "\(rules)")
  #expect(rules.count == kept.others + 1, "\(rules)")
}
