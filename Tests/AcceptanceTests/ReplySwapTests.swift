import Testing
import TypedHTML

// Decision 49: two swaps of one id in one reply, by what htmx 2.0.11's findAndSwapOobElements does with them.

/// A style as `swapOOB:` gives it, by the element's own id: `.outerHTML` is `.replace`.
private let styles: [HxSwapStyle] = [
  .outerHTML, .innerHTML, .textContent, .beforebegin, .afterbegin, .beforeend, .afterend, .delete,
  .noSwap,
]

private func swap(_ style: HxSwapStyle) -> HxSwapOOB {
  if case .outerHTML = style { .replace } else { .byID(style) }
}

private let place: StaticString = "Pages/Jobs.swift"

private func swapped(_ swap: HxSwapOOB, id: ID = "jobs", line: UInt) -> Tr {
  Tr(id: id, hx: Hx(swapOOB: swap), cells: [Td(children: ["x"])], fileID: place, line: line)
}

private func template(_ nodes: any Node...) -> Template {
  Template(children: nodes)
}

/// What a site answers a request with: nodes beside each other, of more than one kind.
private struct Reply: FlowPart {
  let content: [any Flow]
}

private enum Outcome {
  case passes
  /// What the first wrote is gone.
  case losesTheFirst
  /// The first deleted the element, and htmx finds none for the second.
  case findsNoElement
}

private func refusal(line: Int, of outcome: Outcome, first: Int) -> [String] {
  switch outcome {
  case .passes: []
  case .losesTheFirst:
    [
      "Pages/Jobs.swift:\(line): tr#jobs: id \"jobs\" is swapped again in one reply, and this swap takes out all that the swap at Pages/Jobs.swift:\(first) left in the element: swap the element once, with all that it is to hold, or let the one that adds to it, as .byID(.beforeend), run last: htmx runs those in a template after those beside it"
    ]
  case .findsNoElement:
    [
      "Pages/Jobs.swift:\(line): tr#jobs: id \"jobs\" is swapped in one reply after the swap at Pages/Jobs.swift:\(first) deleted the element, so htmx finds none: leave one of the two out: .replace alone puts a new element in its place"
    ]
  }
}

/// Each row is a first swap, and its columns the second in the order of `styles`: "." passes, "L" loses the first and "N"
/// finds no element.
private let table: [(first: HxSwapStyle, seconds: String)] = [
  //                outer inner text before begin end after delete none
  (.outerHTML, "L     L     L    .      .     .   .     L      ."),
  (.innerHTML, "L     L     L    .      .     .   .     L      ."),
  (.textContent, "L     L     L    .      .     .   .     L      ."),
  (.beforebegin, ".     .     .    .      .     .   .     .      ."),
  (.afterbegin, "L     L     L    .      .     .   .     L      ."),
  (.beforeend, "L     L     L    .      .     .   .     L      ."),
  (.afterend, ".     .     .    .      .     .   .     .      ."),
  (.delete, "N     N     N    N      N     N   N     N      ."),
  (.noSwap, ".     .     .    .      .     .   .     .      ."),
]

@Test func eachPairOfSwapsOfOneIDIsJudgedAsHtmxRunsIt() {
  #expect(table.map { "\($0.first)" } == styles.map { "\($0)" })
  for (first, row) in table {
    let outcomes = row.split(separator: " ")
    #expect(outcomes.count == styles.count)
    for (second, letter) in zip(styles, outcomes) {
      let outcome: Outcome =
        letter == "L" ? .losesTheFirst : letter == "N" ? .findsNoElement : .passes
      let reply = [
        template(swapped(swap(first), line: 1)), template(swapped(swap(second), line: 2)),
      ]
      #expect(
        reply.check().map(\.withValue) == refusal(line: 2, of: outcome, first: 1),
        "\(first), then \(second)")
    }
  }
}

/// In one tree the id is refused as written twice, and a swap of it that loses the first has this refusal in its place,
/// as another id would swap another element.
@Test func twoSwapsBesideEachOtherAreRefusedOnce() {
  let reply = [
    Div(id: "jobs", hx: Hx(swapOOB: .replace), children: [], fileID: place, line: 1),
    Div(
      children: [
        Div(id: "jobs", hx: Hx(swapOOB: .replace), children: [], fileID: place, line: 2)
      ]),
  ]
  let found = reply.check()
  #expect(found.map(\.line) == [2])
  #expect(found.first?.rule.contains("is swapped again in one reply") == true, "\(found)")
}

/// htmx swaps what stands beside the templates first, then what each template holds, so the first written is the second
/// run: a replace in a template takes out what an add written after it put there, and an add in one is kept.
@Test func theSwapsOfTemplatesRunAfterThoseBesideThem() {
  let replaced = Reply(content: [
    template(swapped(.replace, line: 1)),
    Ul(items: [Li(id: "jobs", hx: Hx(swapOOB: .byID(.beforeend)), fileID: place, line: 2)]),
  ])
  #expect(
    replaced.check().map(\.withValue) == refusal(line: 1, of: .losesTheFirst, first: 2))
  let added = Reply(content: [
    template(swapped(.byID(.beforeend), line: 1)),
    Ul(items: [Li(id: "jobs", hx: Hx(swapOOB: .replace), fileID: place, line: 2)]),
  ])
  #expect(added.check() == [])
}

/// A third swap names the first of those it follows.
/// A swap that clears a slot loses nothing where the next fills it, and one swap does the work of the two: what is said
/// of the first is true of it too.
@Test func aSwapThatClearsBeforeOneThatFillsIsRefused() {
  let reply = [
    Template(children: [
      Tr(id: "jobs", hx: Hx(swapOOB: .byID(.innerHTML)), cells: [], fileID: place, line: 1)
    ]),
    template(swapped(.byID(.innerHTML), line: 2)),
  ]
  #expect(reply.check().map(\.withValue) == refusal(line: 2, of: .losesTheFirst, first: 1))
}

@Test func aThirdSwapNamesTheFirst() {
  let reply = [
    template(swapped(.replace, line: 1)), template(swapped(.replace, line: 2)),
    template(swapped(.replace, line: 3)),
  ]
  #expect(
    reply.check().map(\.withValue)
      == refusal(line: 2, of: .losesTheFirst, first: 1)
      + refusal(line: 3, of: .losesTheFirst, first: 1))
}

/// A document's templates, a template in a template and one in an element that is itself swapped are read by no swap; a
/// swap by selector is not judged, and two ids are two elements.
@Test func whatNoSwapReadsOrNobodyKnowsPasses() {
  let twice = [
    template(swapped(.replace, line: 1)), template(swapped(.replace, line: 2)),
  ]
  let document = Document(
    lang: "en", head: Head(title: "Jobs"), body: Body(children: twice.map { $0 as any Flow }))
  #expect(document.check() == [])
  let nested = [
    template(swapped(.replace, line: 1)), template(template(swapped(.replace, line: 2))),
  ]
  #expect(nested.check() == [])
  let inSwapped = Reply(content: [
    template(swapped(.replace, line: 1)),
    Div(id: "side", hx: Hx(swapOOB: .replace), children: [template(swapped(.replace, line: 2))]),
  ])
  #expect(inSwapped.check() == [])
  let bySelector = [
    template(swapped(.bySelector(.outerHTML, "#jobs tr"), line: 1)),
    template(swapped(.replace, line: 2)),
  ]
  #expect(bySelector.check() == [])
  let two = [
    template(swapped(.replace, line: 1)), template(swapped(.replace, id: "done", line: 2)),
  ]
  #expect(two.check() == [])
}

/// Of an id that holds a comma, which the swap then names in its value.
@Test func theSwapsOfAnIDThatHtmxWouldSplitAreJudgedToo() {
  let id: ID = "a,b"
  let reply = [
    template(swapped(.byID(.beforeend), id: id, line: 1)),
    template(swapped(.replace, id: id, line: 2)),
    template(swapped(.byID(.beforeend), id: id, line: 3)),
  ]
  #expect(reply.check().map(\.line) == [2])
  let deleted = [
    template(swapped(.byID(.delete), id: id, line: 1)),
    template(swapped(.replace, id: id, line: 2)),
  ]
  #expect(deleted.check().map(\.line) == [2])
}

/// An element with no `hx:` is swapped by the attribute (hx-swap-oob.html's svg circle).
@Test func aSwapInAttributesIsJudgedToo() {
  let reply = (1...2).map { line in
    Template(children: [
      SVG(children: [
        Circle(
          r: 35, id: "jobs", attributes: [Attribute(name: "hx-swap-oob", value: "true")],
          fileID: place, line: UInt(line))
      ])
    ])
  }
  #expect(reply.check().map(\.line) == [2])
}
