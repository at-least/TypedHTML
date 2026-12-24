import Testing
@_spi(Raw) import TypedHTML

// Decision 68: HTML compares a text by its code points, where Swift's == takes two spellings of one accent as equal.

private let composed = "caf\u{E9}"
private let decomposed = "cafe\u{301}"

private func document(_ children: [any Flow]) -> Document {
  Document(lang: "en", head: Head(title: "x"), body: Body(children: children))
}

@Test func twoSpellingsOfAnAccentAreTwoIDs() {
  let page = document([
    Div(id: "\(composed)", children: []), Div(id: "\(decomposed)", children: []),
  ])
  #expect(page.check() == [])
  let twice = document([Div(id: "\(composed)", children: []), Div(id: "\(composed)", children: [])])
  #expect(twice.check().count == 1)
}

/// An element that refers to an id, by each attribute whose reference `check()` judges.
private let references: [(attribute: String, make: @Sendable (String) -> any Flow)] = [
  ("for of a label", { Label(for: "\($0)", children: ["x"]) }),
  ("for of an output", { Output(for: ["\($0)"], children: []) }),
  ("form", { Input(form: "\($0)", type: .hidden) }),
  ("list", { Input(list: "\($0)", type: .text, aria: ARIA(label: "x")) }),
  ("commandfor", { Button(command: .showModal, commandfor: "\($0)", children: ["x"]) }),
  ("popovertarget", { Button(popovertarget: "\($0)", children: ["x"]) }),
  (
    "aria-activedescendant",
    { Div(role: .listbox, aria: ARIA(activedescendant: "\($0)"), children: []) }
  ),
  ("aria-controls", { Div(aria: ARIA(controls: ["\($0)"]), children: []) }),
  ("aria-describedby", { Div(aria: ARIA(describedby: ["\($0)"]), children: []) }),
  ("aria-details", { Div(aria: ARIA(details: "\($0)"), children: []) }),
  ("aria-errormessage", { Input(type: .text, aria: ARIA(errormessage: "\($0)", label: "x")) }),
  ("aria-flowto", { Div(aria: ARIA(flowto: ["\($0)"]), children: []) }),
  ("aria-labelledby", { Section(aria: ARIA(labelledby: ["\($0)"]), children: []) }),
  ("aria-owns", { Div(aria: ARIA(owns: ["\($0)"]), children: []) }),
  ("href", { A(href: URLValue("#" + $0), children: ["x"]) }),
  (
    "href, percent-encoded",
    {
      A(href: URLValue("#" + $0.utf8.map { "%" + String($0, radix: 16) }.joined()), children: ["x"])
    }
  ),
  ("hx-target", { Div(hx: Hx(target: .id("\($0)")), children: []) }),
  (
    "hx-trigger",
    { Div(hx: Hx(trigger: [HxTrigger(.click, from: .element(.id("\($0)")))]), children: []) }
  ),
  ("hx-indicator", { Div(hx: Hx(indicator: [.id("\($0)")]), children: []) }),
  ("hx-disabled-elt", { Div(hx: Hx(disabledElt: [.id("\($0)")]), children: []) }),
  ("hx-include", { Div(hx: Hx(include: [.id("\($0)")]), children: []) }),
  ("hx-sync", { Div(hx: Hx(sync: HxSync(.id("\($0)"))), children: []) }),
  ("fill", { SVG(children: [Path(d: "M0 0", fill: .url("\($0)"))]) }),
  ("stroke", { SVG(children: [Path(d: "M0 0", stroke: .url("\($0)"))]) }),
]

@Test(arguments: references.indices)
func aReferenceSpelledOtherwiseThanTheIDNamesNoElement(index: Int) {
  let (attribute, make) = references[index]
  let spellings = [composed, decomposed]
  for id in spellings {
    for reference in spellings {
      let page = document([Div(id: "\(id)", children: []), make(reference)])
      let found = page.check().map(\.rule).filter {
        $0.hasSuffix("names an id no element has") || $0.hasSuffix(", which no element has")
      }
      let isSame = id.utf8.elementsEqual(reference.utf8)
      #expect(found.count == (isSame ? 0 : 1), "\(attribute): \(found)")
    }
  }
}

/// A label names a control by its id in a fragment too, where no reference is judged but a label for another control is.
@Test func aLabelWhoseForIsSpelledOtherwiseNamesNoControl() {
  func page(for reference: String) -> Document {
    document([
      Label(for: "\(reference)", children: ["Name"]), Input(type: .text, id: "\(composed)"),
      Div(id: "\(decomposed)", children: []),
    ])
  }
  #expect(page(for: composed).check() == [])
  let found = page(for: decomposed).check().map(\.rule)
  #expect(found == ["<input> with no accessible name"])

  func around(for reference: String) -> any Flow {
    Label(for: "\(reference)", children: ["Name", Input(type: .text, id: "\(composed)")])
  }
  #expect(around(for: composed).check() == [])
  let inside = around(for: decomposed).check().map(\.rule)
  #expect(inside == ["<input> inside a <label> for another element"])
}

@Test func anIDAndALabelARawWritesAreReadByTheirCodePoints() {
  func raw(_ html: String) -> Raw { Raw(reason: "a vendor's widget", html: html) }
  let id = Div(id: "\(decomposed)", children: [])
  #expect(document([raw("<i id=\"\(composed)\"></i>"), id]).check() == [])
  func labelled(_ reference: String) -> Document {
    document([
      raw("<label for=\"\(reference)\">Name</label>"), Input(type: .text, id: "\(composed)"),
    ])
  }
  #expect(labelled(composed).check() == [])
  #expect(labelled(decomposed).check().map(\.rule) == ["<input> with no accessible name"])
}

@Test func twoSpellingsOfAnAttributesNameAreTwoAttributes() {
  let twice = Div(
    attributes: [
      Attribute(name: "x-caf\u{E9}", value: "1"), Attribute(name: "x-cafe\u{301}", value: "2"),
    ], children: [])
  #expect(twice.render().refusals == [])
}

/// The public values that hold a text and are compared.
private func values(_ text: String, class: Class) -> [(name: String, value: AnyHashable)] {
  [
    ("ID", AnyHashable("\(text)" as ID)), ("Class", AnyHashable(`class`)),
    ("LanguageTag", AnyHashable("\(text)" as LanguageTag)),
    ("FormName", AnyHashable("\(text)" as FormName)), ("Words", AnyHashable(Words(text))),
    ("URLValue", AnyHashable(URLValue(text))),
    ("CSSSelector", AnyHashable("\(text)" as CSSSelector)),
    ("HxSelector", AnyHashable(HxSelector.closest("\(text)"))),
    ("ButtonCommand", AnyHashable(ButtonCommand.custom("--" + text))),
    ("Alt", AnyHashable(Alt.text(Words(text) ?? "x"))),
    ("Paint.color", AnyHashable(Paint.color(text))),
    ("Paint.url", AnyHashable(Paint.url("\(text)"))),
  ]
}

@Test func aValueIsEqualToOneOfTheSameBytesAlone() {
  for (one, other) in zip(
    values(composed, class: "caf\u{E9}"), values(decomposed, class: "cafe\u{301}"))
  {
    #expect(one.value != other.value, "\(one.name)")
    #expect(Set([one.value, other.value]).count == 2, "\(one.name)")
  }
  for (one, same) in zip(values(composed, class: "caf\u{E9}"), values(composed, class: "caf\u{E9}"))
  {
    #expect(one.value == same.value, "\(one.name)")
    #expect(Set([one.value, same.value]).count == 1, "\(one.name)")
  }
  // A case that holds a text is no other case that writes the same.
  #expect(Paint.color("none") != Paint.noPaint)
  #expect(ButtonCommand.custom("close") != ButtonCommand.close)
}

@Test func twoRefusalsOfTwoSpellingsAreTwo() {
  func refused(_ id: String) -> [Refusal] {
    Div(id: "\(id) x", children: [], fileID: "Pages/Jobs.swift", line: 42).check()
  }
  #expect(refused(composed) == refused(composed))
  #expect(refused(composed) != refused(decomposed))
}

/// Where a text known at run time is compared by a rule of `check()`, or is a key of one of its tables.
private let places: [(name: String, make: @Sendable (String) -> any Node)] = [
  ("ids", { document([Div(id: "\($0)", children: []), Div(id: "\($0)a", children: [])]) }),
  (
    "references",
    {
      document([
        Div(id: "\($0)a", aria: ARIA(describedby: ["\($0)a", "\($0)a"]), children: [])
      ])
    }
  ),
  (
    "a label's for",
    {
      document([Label(for: "\($0)a", children: ["x"]), Input(type: .text, id: "\($0)a")])
    }
  ),
  (
    "a for around a control",
    {
      Label(for: "\($0)a", children: ["x", Input(type: .text, id: "\($0)a")])
    }
  ),
  ("a fragment", { document([A(href: URLValue("#" + $0), id: "\($0)", children: ["x"])]) }),
  ("an alt", { Button(children: [Img(alt: .text(Words($0) ?? "x"), src: "/i")]) }),
  (
    "a placeholder and a title",
    {
      Div(children: [Input(placeholder: $0, type: .text), Span(title: Words($0), children: [])])
    }
  ),
  (
    "an attribute a rule reads",
    {
      Video(
        resource: .src("/v"),
        tracks: [Track(src: "/t", attributes: [Attribute(name: "kind", value: $0)])])
    }
  ),
  ("text", { document([Button(children: [$0]), P(children: [$0])]) }),
  (
    "a Raw's ids and labels",
    {
      document([
        Raw(reason: "x", html: "<i id=\"\($0)a\"></i><label for=\"\($0)b\">x</label>"),
        Input(type: .text, id: "\($0)b"),
      ])
    }
  ),
  ("a Raw's names", { Raw(reason: "x", html: "<\($0) \($0)=\"1\"></\($0)>") }),
]

@Test(arguments: places.indices)
func aLongRunOfCombiningMarksIsCheckedInATimeThatGrowsAsItDoes(index: Int) {
  let place = places[index]
  let growth = Growth(
    from: 1 << 13, of: { place.make("a" + String(repeating: "\u{301}\u{323}", count: $0 / 4)) },
    walk: { _ = $0.check() })
  #expect(growth.isLinear, "\(place.name): \(growth)")
}
