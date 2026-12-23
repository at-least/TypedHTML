import Testing
import TypedHTML

// Decision 68.

/// Where a text known at run time stands.
private struct Place: Sendable {
  let make: @Sendable (String) -> any Flow

  init(_ make: @escaping @Sendable (String) -> any Flow) {
    self.make = make
  }
}

private let places: [Place] = [
  Place { Div(children: [$0]) },
  Place { Div(children: [Words($0) ?? "x"]) },
  Place {
    Div(
      title: "\(Words($0) ?? "x") \(Words($0) ?? "x")", aria: ARIA(label: Words($0)), children: [])
  },
  Place { Form(name: $0, children: []) },
  Place { Div(attributes: [Attribute(name: "x-data", value: $0)], children: []) },
  Place { Object(attributes: [Attribute(name: "data", value: $0)], children: []) },
  Place { Div(id: "\($0)", children: []) },
  Place {
    Div(aria: ARIA(controls: ["\($0)a", "\($0)b"]), children: [Label(for: "\($0)a", children: [])])
  },
  Place { A(href: URLValue($0), children: ["x"]) },
  Place { A(href: URLValue("#" + $0), children: ["x"]) },
  Place { Div(hx: Hx(target: .css("\($0)")), children: []) },
  Place { Div(hx: Hx(target: .css("#\($0)")), children: []) },
  Place { Div(hx: Hx(target: .closest("\($0)"), sync: HxSync(.find("\($0)"))), children: []) },
  Place { Div(hx: Hx(target: .id("\($0)")), children: []) },
  Place {
    Div(
      hx: Hx(
        indicator: [.css("\($0)"), .inherit], disabledElt: [.css("\($0)"), .next("\($0)")],
        include: [.previous("\($0)")]), children: [])
  },
  Place { Div(hx: Hx(trigger: [HxTrigger(.click, from: .element(.css("\($0)")))]), children: []) },
  Place {
    Div(
      hx: Hx(trigger: [HxTrigger(.click, from: .element(.id("\($0)")), target: "\($0) x")]),
      children: [])
  },
  Place {
    Div(hx: Hx(trigger: [HxTrigger(.custom($0)), HxTrigger(.custom($0 + "x"))]), children: [])
  },
  Place { Div(hx: Hx(trigger: [HxTrigger(.custom($0 + "[1]"))]), children: []) },
  Place { Div(hx: Hx(vals: ["a": $0, "b": $0]), children: []) },
  Place { Div(hx: Hx(headers: ["a": $0]), children: []) },
  Place {
    Div(
      hx: Hx(select: "\($0)", confirm: Words($0), swapOOB: .bySelector(.innerHTML, "\($0)")),
      children: [])
  },
  Place { Div(hx: Hx(params: .only([$0, $0])), children: []) },
  Place {
    Div(
      hx: Hx(swap: HxSwap(.innerHTML, scroll: .topOf("\($0)"), show: .bottomOf("\($0) x"))),
      children: [])
  },
  Place { Input(name: "\($0)") },
  Place { Input(name: FormName(ID(stringLiteral: "\($0)")), id: "\($0)") },
  Place { Div(lang: "\($0)", children: []) },
  Place {
    Div(
      dataset: [
        DataAttribute(name: "x", value: $0), DataAttribute(name: "y", value: Words($0) ?? "x"),
      ], children: [])
  },
  Place { Button(command: .custom($0), commandfor: "x", children: ["x"]) },
  Place { Button(command: .custom("--" + $0), commandfor: "x", children: ["x"]) },
  Place { Img(alt: .text(Words($0) ?? "x"), srcset: $0) },
  Place { Div(id: ("\($0)" as ID).extended(by: "\($0)"), children: []) },
  Place { SVG(children: [Path(d: $0, fill: .color($0), stroke: .url("\($0)"))]) },
  Place { Div(children: [KitRefusal("x", value: $0, rule: $0)]) },
  Place { A(href: URLValue("javascript:" + $0).named($0), children: []) },
]

/// A letter and then combining marks of two kinds in turn, which Swift sorts by kind before it compares or hashes the
/// text, in the square of their number.
private func marks(bytes: Int) -> String {
  "a" + String(repeating: "\u{301}\u{323}", count: bytes / 4)
}

/// The limit stands between two times of a debug build on an x86-64 desktop: 2.5 s for the page, whose every walk is
/// linear, and 32 s for one comparison by `==` of one such text in one place (0.126 s at a 16th of its length, and
/// 16 times the length takes 256 times as long).
@Test func aPageOfLongRunsOfCombiningMarksIsRenderedInOneWalkOfEach() throws {
  let (written, given) = try onThread(stackSize: 1 << 20, limit: .seconds(20)) {
    let text = marks(bytes: 1 << 20)
    let page = Div(children: places.map { $0.make(text) })
    return (page.render().html.utf8.count, text.utf8.count)
  }
  #expect(written > places.count * given)
}

/// By canonical order "e" and an accent, which is "é", stands after "z".
@Test func theKeysOfValsAndHeadersAreInTheOrderOfTheirBytes() {
  let fields = ["z": "1", "e\u{301}": "2", "a": "3"]
  let json =
    "{&quot;a&quot;:&quot;3&quot;,&quot;e\u{301}&quot;:&quot;2&quot;,&quot;z&quot;:&quot;1&quot;}"
  let html = Div(hx: Hx(vals: fields, headers: fields), children: []).render().html
  #expect(html.utf8.elementsEqual("<div hx-vals=\"\(json)\" hx-headers=\"\(json)\"></div>".utf8))
}
