import Testing
import TypedHTML

// Decision 33: check() takes a time that grows as the page does, whatever stands beside what.

/// A page that grows by one kind of element, of which each is judged by the others.
private struct Shape: Sendable {
  let name: String
  /// How many refusals `check()` returns for a page of `count`.
  let refusals: @Sendable (_ count: Int) -> Int
  let page: @Sendable (_ count: Int) -> any Node

  init(
    _ name: String, refusals: @escaping @Sendable (_ count: Int) -> Int = { _ in 0 },
    page: @escaping @Sendable (_ count: Int) -> any Node
  ) {
    self.name = name
    self.refusals = refusals
    self.page = page
  }
}

private func spanning(_ rowspan: Int) -> Td {
  Td(rowspan: rowspan, children: [])
}

private func cols(_ count: Int, spanning span: Int) -> Colgroup {
  Colgroup(
    cols: (0..<count).map { _ in Col(attributes: [Attribute(name: "span", value: "\(span)")]) })
}

private let shapes: [Shape] = [
  Shape("siblings") { count in Ul(items: (0..<count).map { _ in Li(children: ["x"]) }) },
  Shape(
    "siblings, each refused", refusals: { $0 - 1 },
    page: { count in
      Div(children: (0..<count).map { _ in Span(id: "same", children: []) })
    }),
  Shape(
    "the controls of one label", refusals: { $0 - 1 },
    page: { count in
      Label(children: ["x"] + (0..<count).map { _ in Input(type: .text) })
    }),
  Shape(
    "the controls of one id in its label with no words", refusals: { 2 * $0 - 1 },
    page: { count in
      Document(
        lang: "en", head: Head(title: "x"),
        body: Body(children: [
          Label(for: "same", children: (0..<count).map { _ in Input(type: .text, id: "same") })
        ]))
    }),
  Shape(
    "the controls of one id in its label, each with words", refusals: { $0 - 1 },
    page: { count in
      Label(
        for: "same",
        children: (0..<count).map { _ in Select(id: "same", options: [Option(text: "x")]) })
    }),
  Shape(
    "controls and labels with no words, all of one id", refusals: { 2 * $0 - 1 },
    page: { count in
      Document(
        lang: "en", head: Head(title: "x"),
        body: Body(
          children: (0..<count).map { _ in Label(for: "same", children: []) }
            + (0..<count).map { _ in Input(type: .text, id: "same") }))
    }),
  Shape(
    "the swaps of one id, each in a template of its own", refusals: { $0 - 1 },
    page: { count in
      (0..<count).map { _ in
        Template(children: [Div(id: "same", hx: Hx(swapOOB: .replace), children: [])])
      }
    }),
  Shape("rows, each with a th of its column group") { count in
    Table(
      colgroups: [Colgroup(cols: [Col()])],
      rows: .rows((0..<count).map { _ in Tr(cells: [Th(scope: .colgroup, children: [])]) }))
  },
  Shape("the th of a row, each with its col") { count in
    Table(
      colgroups: [Colgroup(cols: (0..<count).map { _ in Col() })],
      rows: .rows([Tr(cells: (0..<count).map { _ in Th(scope: .colgroup, children: []) })]))
  },
  Shape(
    "rows below a row as wide", refusals: { $0 },
    page: { count in
      Table(
        colgroups: [Colgroup(cols: [Col()])],
        rows: .rows(
          [Tr(cells: (0..<count).map { _ in spanning(0) })]
            + (0..<count).map { _ in Tr(cells: [Th(scope: .colgroup, children: [])]) }))
    }),
  Shape("row groups, each with a th, beside cols of a span") { count in
    Table(
      colgroups: [cols(count, spanning: 100)],
      rows: .bodies(
        (0..<count).map { _ in Tbody(rows: [Tr(cells: [Th(scope: .colgroup, children: [])])]) }))
  },
  Shape(
    "rows below a row whose cells cover the cols of a span", refusals: { $0 },
    page: { count in
      Table(
        colgroups: [cols(count, spanning: 20)],
        rows: .rows(
          [Tr(cells: (0..<count).map { _ in Td(colspan: 20, rowspan: 0, children: []) })]
            + (0..<count).map { _ in Tr(cells: [Th(scope: .colgroup, children: [])]) }))
    }),
  Shape("the buttons of a disabled fieldset, hidden from assistive technology") { count in
    Fieldset(
      disabled: true,
      children: (0..<count).map { _ in Button(aria: ARIA(hidden: true), children: ["x"]) })
  },
]

/// Each shape by itself, so a square left in one is not hidden by the time of the others.
@Test(arguments: shapes.indices)
func checkTakesATimeThatGrowsAsThePageDoes(index: Int) {
  let shape = shapes[index]
  var found = 0
  let growth = Growth(from: 256, of: shape.page) { found = $0.check().count }
  #expect(growth.isLinear, "\(shape.name): \(growth)")
  #expect(found == shape.refusals(growth.short * Growth.factor), "\(shape.name)")
}
