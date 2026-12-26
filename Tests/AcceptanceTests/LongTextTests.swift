import Testing
import TypedHTML

// Decision 68.

/// Where a text known at run time stands.
private struct Place: Sendable {
  let name: String
  let make: @Sendable (String) -> any Flow

  init(_ name: String, _ make: @escaping @Sendable (String) -> any Flow) {
    self.name = name
    self.make = make
  }
}

private let places: [Place] = [
  Place("a child") { Div(children: [$0]) },
  Place("Words as a child") { Div(children: [Words($0) ?? "x"]) },
  Place("Words") {
    Div(
      title: "\(Words($0) ?? "x") \(Words($0) ?? "x")", aria: ARIA(label: Words($0)), children: [])
  },
  Place("a String attribute") { Form(name: $0, children: []) },
  Place("Attribute(value:)") {
    Div(attributes: [Attribute(name: "x-data", value: $0)], children: [])
  },
  Place("Attribute(value:) that is a URL") {
    Object(attributes: [Attribute(name: "data", value: $0)], children: [])
  },
  Place("an ID") { Div(id: "\($0)", children: []) },
  Place("an ID beside preserve:") { Div(id: "\($0)", hx: Hx(preserve: true), children: []) },
  Place("an ID beside preserve: that is no name in CSS") {
    Div(id: "1\($0)", hx: Hx(preserve: true), children: [])
  },
  Place("two IDs and a reference") {
    Div(aria: ARIA(controls: ["\($0)a", "\($0)b"]), children: [Label(for: "\($0)a", children: [])])
  },
  Place("a URLValue") { A(href: URLValue($0), children: ["x"]) },
  Place("a fragment's URLValue") { A(href: URLValue("#" + $0), children: ["x"]) },
  Place("target: .css") { Div(hx: Hx(target: .css("\($0)")), children: []) },
  Place("target: .css of #") { Div(hx: Hx(target: .css("#\($0)")), children: []) },
  Place("target: .closest and sync:") {
    Div(hx: Hx(target: .closest("\($0)"), sync: HxSync(.find("\($0)"))), children: [])
  },
  Place("target: .id") { Div(hx: Hx(target: .id("\($0)")), children: []) },
  Place("indicator:, disabledElt: and include:") {
    Div(
      hx: Hx(
        indicator: [.css("\($0)"), .inherit], disabledElt: [.css("\($0)"), .next("\($0)")],
        include: [.previous("\($0)")]), children: [])
  },
  Place("a trigger's from:") {
    Div(hx: Hx(trigger: [HxTrigger(.click, from: .element(.css("\($0)")))]), children: [])
  },
  Place("a trigger's from: .id and target:") {
    Div(
      hx: Hx(trigger: [HxTrigger(.click, from: .element(.id("\($0)")), target: "\($0) x")]),
      children: [])
  },
  Place("HxEvent.custom") {
    Div(hx: Hx(trigger: [HxTrigger(.custom($0)), HxTrigger(.custom($0 + "x"))]), children: [])
  },
  Place("HxEvent.custom refused") {
    Div(hx: Hx(trigger: [HxTrigger(.custom($0 + "[1]"))]), children: [])
  },
  Place("a value of vals:") { Div(hx: Hx(vals: ["a": $0, "b": $0]), children: []) },
  Place("a value of headers:") { Div(hx: Hx(headers: ["a": $0]), children: []) },
  Place("select:, confirm: and swapOOB:") {
    Div(
      hx: Hx(select: "\($0)", confirm: Words($0), swapOOB: .bySelector(.innerHTML, "\($0)")),
      children: [])
  },
  Place("params:") { Div(hx: Hx(params: .only([$0, $0])), children: []) },
  Place("scroll: and show:") {
    Div(
      hx: Hx(swap: HxSwap(.innerHTML, scroll: .topOf("\($0)"), show: .bottomOf("\($0) x"))),
      children: [])
  },
  Place("section: of an Autocomplete") {
    Input(autocomplete: .field(.email, section: $0))
  },
  Place("the name of an AutofillField") {
    Textarea(autocomplete: AutofillField(rawValue: $0).map { .field($0) }, text: $0)
  },
  Place("the names of an AutofillAddress and an AutofillContact") {
    Textarea(
      autocomplete: .field(
        .email, address: AutofillAddress(rawValue: $0), contact: AutofillContact(rawValue: $0)),
      text: $0)
  },
  Place("the name of an InputType, a Dir and a Role") {
    Input(
      type: InputType(rawValue: $0), value: $0, dir: Dir(rawValue: $0), role: Role(rawValue: $0))
  },
  Place("a FormName") { Input(name: "\($0)") },
  Place("a FormName from an ID") { Input(name: FormName(ID(stringLiteral: "\($0)")), id: "\($0)") },
  Place("a LanguageTag") { Div(lang: "\($0)", children: []) },
  Place("DataAttribute(value:)") {
    Div(
      dataset: [
        DataAttribute(name: "x", value: $0), DataAttribute(name: "y", value: Words($0) ?? "x"),
      ], children: [])
  },
  Place("ButtonCommand.custom refused") {
    Button(command: .custom($0), commandfor: "x", children: ["x"])
  },
  Place("ButtonCommand.custom") {
    Button(command: .custom("--" + $0), commandfor: "x", children: ["x"])
  },
  Place("alt: and srcset:") { Img(alt: .text(Words($0) ?? "x"), srcset: $0) },
  Place("ID.extended(by:)") { Div(id: ("\($0)" as ID).extended(by: "\($0)"), children: []) },
  Place("ID.extended(byKey:)") {
    Div(id: ("a" as ID).extended(byKey: $0), hx: Hx(preserve: true), children: [])
  },
  Place("a Path's d, a Paint's color and its ID") {
    SVG(children: [Path(d: $0, fill: .color($0), stroke: .url("\($0)"))])
  },
  Place("a KitRefusal") { Div(children: [KitRefusal("x", value: $0, rule: $0)]) },
  Place("the value of an hx-swap-oob beside an id that htmx splits") {
    Div(children: [
      $0,
      SVG(children: [
        Circle(r: 1, id: "a,b", attributes: [Attribute(name: "hx-swap-oob", value: $0)])
      ]),
    ])
  },
  Place("a refused URLValue under a name") {
    A(href: URLValue("javascript:" + $0).named($0), children: [])
  },
]

/// A letter and then combining marks of two kinds in turn, which Swift sorts by kind before it compares or hashes the
/// text, in the square of their number.
private func marks(bytes: Int) -> String {
  "a" + String(repeating: "\u{301}\u{323}", count: bytes / 4)
}

/// Each place by itself, so one comparison by `==` left in one of them is not hidden by the time of the others. The
/// long text, walked last, stands whole in the page or, refused, as the value its refusal holds.
@Test func aLongRunOfCombiningMarksIsBuiltAndRenderedInATimeThatGrowsAsItDoes() {
  for place in places {
    var rendered: Rendered?
    let growth = Growth(from: 1 << 13, of: marks) { rendered = place.make($0).render() }
    #expect(growth.isLinear, "\(place.name): \(growth)")
    let long = marks(bytes: growth.short * Growth.factor)
    let texts = [rendered?.html] + (rendered?.refusals.map(\.value) ?? [])
    let longest = texts.compactMap { $0?.utf8.count }.max() ?? 0
    #expect(longest >= long.utf8.count, "\(place.name): the longest text is \(longest) bytes")
  }
}

/// By canonical order "e" and an accent, which is "é", stands after "z".
@Test func theKeysOfValsAndHeadersAreInTheOrderOfTheirBytes() {
  let fields = ["z": "1", "e\u{301}": "2", "a": "3"]
  let json =
    "{&quot;a&quot;:&quot;3&quot;,&quot;e\u{301}&quot;:&quot;2&quot;,&quot;z&quot;:&quot;1&quot;}"
  let html = Div(hx: Hx(vals: fields, headers: fields), children: []).render().html
  #expect(html.utf8.elementsEqual("<div hx-vals=\"\(json)\" hx-headers=\"\(json)\"></div>".utf8))
}
