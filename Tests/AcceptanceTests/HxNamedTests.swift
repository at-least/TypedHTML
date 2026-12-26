import Testing
import TypedHTML

// Decision 48: a kit's part names the page's Hx with its own parameter's name and the line it passes on, and what the
// element that takes the Hx refuses of it stands there, with no element that the page never wrote.

private func named(_ hx: Hx) -> Hx {
  hx.named("ConsoleTableBody hx", fileID: "Pages/Jobs.swift", line: 12)
}

private func body(_ hx: Hx, id: ID?) -> Tbody {
  Tbody(id: id, hx: hx, rows: [], fileID: "Kit/Table.swift", line: 1)
}

private func refusals(_ node: some Node) -> [String] {
  node.check().map(\.withValue)
}

/// Each refusal that an element has of an `Hx` for its own id, unnamed and named. The name stands in the place of "Tbody's
/// hx gives", "the element" in that of the Tbody in the fix, and the rest is one text.
@Test(
  arguments: [
    (Hx(preserve: true), nil),
    (Hx(swapOOB: .replace), nil),
    (Hx(swapOOB: .byID(.beforeend)), nil),
    (Hx(swapOOB: .replace, preserve: true), "rows"),
    (Hx(swapOOB: .byID(.delete), preserve: true), "rows"),
  ] as [(Hx, ID?)])
func anHxAKitNamesIsRefusedNamingItsParameterInPlaceOfTheElement(hx: Hx, id: ID?) throws {
  let place = id == nil ? "tbody: " : "tbody#rows: "
  let unnamed = refusals(body(hx, id: id))
  #expect(unnamed.count == 1)
  let text = try #require(unnamed.first)
  let subject = "Kit/Table.swift:1: \(place)Tbody's hx gives "
  #expect(text.hasPrefix(subject), "\(text)")
  let rule = text.dropFirst(subject.count).replacing(
    "give Tbody its id:", with: "give the element its id:")
  #expect(
    refusals(body(named(hx), id: id)) == [
      "Pages/Jobs.swift:12: \(place)ConsoleTableBody hx: \(rule)"
    ])
  #expect(!rule.contains("Tbody"), "\(rule)")
}

@Test func aNamedHxThatKeepsAnElementWithNoIDIsToldToGiveTheElementOne() {
  #expect(
    refusals(body(named(Hx(preserve: true)), id: nil)) == [
      "Pages/Jobs.swift:12: tbody: ConsoleTableBody hx: preserve: true with no id: htmx keeps the page's element of the id that the reply's has, and keeps nothing without one: give the element its id:, the same in the page and in the reply"
    ])
}

/// Decision 69: a swap by a selector hangs on the element's id, so the element refuses it, one that a part added too.
@Test(arguments: [HxSwapStyle.outerHTML, .delete])
func aSwapByASelectorThatLosesTheKeptElementIsRefusedUnderTheNameOfTheHx(style: HxSwapStyle) {
  let hx = named(Hx(preserve: true)).swappingOOB(
    .bySelector(style, "#rows"), fileID: "Pages/Jobs.swift", line: 13)
  let found = refusals(body(hx, id: "rows"))
  #expect(found.count == 2, "\(found)")
  #expect(
    found.last?.hasPrefix(
      "Pages/Jobs.swift:12: tbody#rows: ConsoleTableBody hx: both preserve: true, ") == true,
    "\(found)")
}

/// Decision 69: one by the element's own id is refused where the kit calls for it, under the name that the `Hx` has.
@Test func aSwapThatLosesTheElementThatANamedHxKeepsIsRefusedAtTheCallUnderItsName() {
  for swap in [HxSwapOOB.replace, .byID(.delete)] {
    let page = Hx(preserve: true)
    let hx = named(page).swappingOOB(swap, fileID: "Pages/Jobs.swift", line: 13)
    let unnamed = page.swappingOOB(swap, fileID: "Pages/Jobs.swift", line: 13)
    let found = refusals(body(hx, id: "rows"))
    #expect(found.count == 1, "\(found)")
    #expect(
      found.first?.hasPrefix(
        "Pages/Jobs.swift:13: tbody#rows: ConsoleTableBody hx: preserve: true in the Hx given ")
        == true, "\(found)")
    #expect(
      found
        == refusals(body(unnamed, id: "rows")).map {
          $0.replacing("Hx swappingOOB: ", with: "ConsoleTableBody hx: ")
        })
  }
}

/// A kit adds a question and a swap to an `Hx` before it names it or after.
@Test func theNameOfAnHxGoesAlongInWhicheverOrderAKitAddsToIt() {
  let hx = Hx(request: .get("/rows"))
  let orders: [Hx] = [
    named(hx).confirming("Sure?").swappingOOB(.replace),
    named(hx).swappingOOB(.replace).confirming("Sure?"),
    named(hx.confirming("Sure?")).swappingOOB(.replace),
    named(hx.swappingOOB(.replace)).confirming("Sure?"),
    named(hx.confirming("Sure?").swappingOOB(.replace)),
  ]
  for order in orders {
    #expect(
      refusals(body(order, id: nil)) == [
        "Pages/Jobs.swift:12: tbody: ConsoleTableBody hx: swapOOB: .replace with no id: htmx swaps it for the element of the same id, and swaps nothing without one: give the element its id:, or name the element to swap with .bySelector"
      ])
    #expect(
      body(order, id: "rows").render().html
        == #"<tbody id="rows" hx-get="/rows" hx-confirm="Sure?" hx-swap-oob="true"></tbody>"#)
  }
  // Decision 69: what the call that adds the swap refuses has the name too, given after the call or before.
  let kept = Hx(request: .get("/rows"), preserve: true)
  func swapping(_ hx: Hx) -> Hx {
    hx.swappingOOB(.replace, fileID: "Pages/Jobs.swift", line: 13)
  }
  for order in [
    swapping(named(kept)), named(swapping(kept)), named(swapping(kept).confirming("Sure?")),
    named(swapping(kept.confirming("Sure?"))), swapping(named(kept.confirming("Sure?"))),
    named(swapping(kept)).confirming("Sure?"),
  ] {
    let found = refusals(body(order, id: "rows"))
    #expect(found.count == 1, "\(found)")
    #expect(
      found.first?.hasPrefix(
        "Pages/Jobs.swift:13: tbody#rows: ConsoleTableBody hx: preserve: true in the Hx given ")
        == true, "\(found)")
    #expect(!body(order, id: "rows").render().html.contains("hx-preserve"))
  }
}

@Test func aNamedHxWritesWhatItWroteAndIsRefusedForNothingMore() {
  let hx = Hx(request: .get("/rows"), confirm: "Sure?", preserve: true)
  let taken = body(named(hx), id: "rows")
  #expect(taken.render().html == body(hx, id: "rows").render().html)
  #expect(taken.check() == [])
}

/// What the `Hx`'s init and its values refused stands at the page's line of the `Hx` already.
@Test func whatTheInitOfANamedHxRefusedKeepsItsLineAndItsWords() {
  let hx = Hx(
    target: .inherit, trigger: [.every(.zero, fileID: "Pages/Jobs.swift", line: 8)],
    fileID: "Pages/Jobs.swift", line: 7)
  let unnamed = refusals(body(hx, id: "rows"))
  #expect(unnamed.count == 2)
  #expect(refusals(body(named(hx), id: "rows")) == unnamed)
}

/// Decision 69: the id is at fault, so its refusal is the id's: the element's, or under a name of the id's own.
@Test func anIDBesideANamedHxKeepsItsOwnRefusal() {
  let hx = Hx(preserve: true)
  let id: ID = "2026"
  let unnamed = refusals(body(hx, id: id))
  #expect(unnamed.count == 1)
  #expect(refusals(body(named(hx), id: id)) == unnamed)
  let ofItsOwn = refusals(
    body(named(hx), id: id.named("ConsoleTableBody id", fileID: "Pages/Jobs.swift", line: 14)))
  #expect(ofItsOwn.count == 1)
  #expect(
    ofItsOwn.first?.hasPrefix(
      #"Pages/Jobs.swift:14: tbody#2026: ConsoleTableBody id: ID "2026" stands beside "#) == true,
    "\(ofItsOwn)")
}

/// No element takes it there, so nothing that hangs on an element's id is refused.
@Test func aNamedHxWrittenIntoNoElementIsRefusedForWhatItsInitAndACallOnItRefused() {
  let hx = Hx(
    target: .inherit, swapOOB: .replace, preserve: true, fileID: "Pages/Jobs.swift", line: 7)
  let twice = named(hx).confirming(" ", fileID: "Pages/Jobs.swift", line: 9)
  let found = refusals(Div(children: [KitRefusal(refusing: twice)]))
  #expect(found.count == 2, "\(found)")
  #expect(
    found.first
      == "Pages/Jobs.swift:7: div: Hx: .inherit names what an ancestor's list names, so it stands only in include, indicator or disabledElt"
  )
  #expect(found.last?.hasPrefix(#"Pages/Jobs.swift:9: div: Words " " are"#) == true, "\(found)")
  #expect(Div(children: [KitRefusal(refusing: named(Hx(preserve: true)))]).check() == [])
}
