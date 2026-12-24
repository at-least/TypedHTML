import Testing
import TypedHTML

// Decision 53: a part that holds itself more than once ends. A walk that does not end is stopped by no test's time
// limit, so each render and check here runs on a thread of its own (`onThread`), whose limit reports it.

private struct Walked: Equatable, Sendable {
  let html: String
  /// What the render recorded.
  let refusals: [String]
  /// What `check()` returned.
  let found: [String]
}

private func walked(_ page: @escaping @Sendable () -> any Node) throws -> Walked {
  try onThread(stackSize: 524_288, limit: .seconds(10)) {
    let rendered = page().render()
    return Walked(
      html: rendered.html, refusals: rendered.refusals.map(\.withValue),
      found: page().check().map(\.withValue))
  }
}

private func pastTheCap(_ part: String) -> String {
  "\(part):0: nested deeper than 128 elements and parts: check() names the path; build the deep levels as a list of siblings, and give a part that contains itself a case that holds none of it"
}

private struct Twice: FlowPart {
  var content: [any Flow] {
    [Twice(), Twice()]
  }
}

@Test(.timeLimit(.minutes(1))) func aPartThatHoldsItselfTwiceEndsWithOneRefusal() throws {
  #expect(
    try walked { Twice() }
      == Walked(
        html: "", refusals: [pastTheCap("Twice")],
        found: [
          "Twice:0: Twice > Twice > Twice > … > Twice > Twice > Twice > Twice: nested deeper than 128 elements and parts: Twice contains itself; give its content a case that holds no Twice"
        ]))
}

private struct TwicePhrasing: PhrasingPart {
  var content: [any Phrasing] {
    ["a", TwicePhrasing(), TwicePhrasing()]
  }
}

/// A `PhrasingPart` is entered by its own code in the check.
@Test(.timeLimit(.minutes(1))) func aPhrasingPartThatHoldsItselfTwiceEnds() throws {
  let got = try walked { TwicePhrasing() }
  #expect(got.html == String(repeating: "a", count: 128))
  #expect(got.refusals == [pastTheCap("TwicePhrasing")])
  #expect(got.found.count == 1, "check() found \(got.found)")
}

private struct Ping: FlowPart {
  var content: [any Flow] {
    [Div(children: [Pong(), Pong()])]
  }
}

private struct Pong: FlowPart {
  var content: [any Flow] {
    [Ping(), Ping()]
  }
}

@Test(.timeLimit(.minutes(1))) func twoPartsThatHoldEachOtherTwiceEnd() throws {
  let got = try walked { Ping() }
  #expect(got.refusals.count == 1, "the render refused \(got.refusals)")
  #expect(got.found.count == 1, "check() found \(got.found)")
  #expect(
    got.found.first?.hasSuffix(
      ": Ping and Pong contain each other; give one's content a case that holds none of them")
      == true, "check() found \(got.found)")
}

private struct Thread: FlowPart {
  var content: [any Flow] {
    [Message(), Message()]
  }
}

private struct Message: FlowPart {
  var content: [any Flow] {
    [Article(children: [Answers(), Answers()])]
  }
}

private struct Answers: FlowPart {
  var content: [any Flow] {
    [Thread(), Thread()]
  }
}

@Test(.timeLimit(.minutes(1))) func threePartsThatHoldEachOtherTwiceEnd() throws {
  let got = try walked { Thread() }
  #expect(got.refusals.count == 1, "the render refused \(got.refusals)")
  #expect(got.found.count == 1, "check() found \(got.found)")
  #expect(
    got.found.first?.hasSuffix(
      ": Thread and Message and Answers contain each other; give one's content a case that holds none of them"
    ) == true, "check() found \(got.found)")
}

/// The replies of a site's rows, by the row they answer: 1 and 2 answer each other, two rows a level.
private let answering = [1: [2, 2], 2: [1, 1]]

private struct Answer: FlowPart {
  let row: Int

  var content: [any Flow] {
    [Div(children: (answering[row] ?? []).map { Answer(row: $0) })]
  }
}

private struct Foot: FlowPart {
  var content: [any Flow] {
    // A link with no name is refused by the check alone, so its refusal says that the check walked it.
    [Footer(id: "foot", children: [A(href: "/", children: [])])]
  }
}

@Test(.timeLimit(.minutes(1))) func whatStandsAfterAnEndlessPartIsWrittenAndChecked() throws {
  let got = try walked {
    Body(children: [Answer(row: 1), P(children: ["after"]), Foot()])
  }
  #expect(got.html.hasPrefix("<body><div><div>"))
  #expect(
    got.html.hasSuffix(#"</div><p>after</p><footer id="foot"><a href="/"></a></footer></body>"#),
    "the page ends in \(got.html.suffix(80))")
  #expect(got.refusals == [pastTheCap("Answer")])
  #expect(got.found.count == 2, "check() found \(got.found)")
  #expect(got.found.first?.contains("Answer contains itself") == true, "\(got.found)")
  #expect(got.found.last?.contains(": body > footer#foot > a: ") == true, "\(got.found)")
}

private struct Badge: PhrasingPart {
  var content: [any Phrasing] {
    [Span(children: ["new"])]
  }
}

/// A part of one row of a list that holds the next level, `levels` deep, a badge in each leaf.
private struct Level: FlowPart {
  let levels: Int

  var content: [any Flow] {
    levels == 0 ? [Badge(), Badge()] : [Level(levels: levels - 1)]
  }
}

/// A part that stands once on the path past the cap holds none of itself: it is left out there alone.
@Test(.timeLimit(.minutes(1))) func aBadgePastTheCapIsWrittenElsewhereOnThePage() throws {
  let got = try walked { Main(children: [Level(levels: 126), P(children: [Badge()])]) }
  #expect(got.html == "<main><p><span>new</span></p></main>")
  #expect(got.refusals == [pastTheCap("Badge")])
  #expect(got.found.count == 1, "check() found \(got.found)")
}

/// One reply below another, each a part and an element.
private struct Chain: FlowPart {
  let replies: Int

  var content: [any Flow] {
    [Div(children: replies == 1 ? ["last"] : [Chain(replies: replies - 1)])]
  }
}

/// Data nests a few threads past the cap that have an end: the thread after them is written whole.
@Test(.timeLimit(.minutes(1))) func aFewThreadsPastTheCapLeaveTheNextWhole() throws {
  let deep = [70, 80, 90]
  let got = try walked { Main(children: (deep + [3]).map { Chain(replies: $0) }) }
  let cut = String(repeating: "<div>", count: 64) + String(repeating: "</div>", count: 64)
  #expect(
    got.html == "<main>" + cut + cut + cut + "<div><div><div>last</div></div></div></main>")
  #expect(got.refusals == [pastTheCap("Chain")])
  #expect(got.found.count == 1, "check() found \(got.found)")
}

/// A thread of a page of many, which ends in a link with no name: the check alone refuses it, so its refusal says that the
/// check walked a thread whole.
private struct LinkedThread: FlowPart {
  let replies: Int

  var content: [any Flow] {
    [
      Div(
        children: replies == 1
          ? [A(href: "/", children: [])] : [LinkedThread(replies: replies - 1)])
    ]
  }
}

/// Decision 53's `holdLimit`: a page of more threads too deep than it, each with a short one after it. The sixteenth is
/// written down to the cap, as those before it, and no thread after it is.
@Test(.timeLimit(.minutes(1))) func theThreadsAfterTheSixteenthTooDeepAreLeftOut() throws {
  let got = try walked {
    Main(children: (0..<20).flatMap { _ in [LinkedThread(replies: 70), LinkedThread(replies: 1)] })
  }
  let cut = String(repeating: "<div>", count: 64) + String(repeating: "</div>", count: 64)
  let whole = #"<div><a href="/"></a></div>"#
  #expect(
    got.html == "<main>" + String(repeating: cut + whole, count: 15) + cut + "</main>")
  #expect(got.refusals == [pastTheCap("LinkedThread")])
  #expect(got.found.count == 1 + 15, "check() found \(got.found)")
}

/// Five types that each hold themselves and the next, as a tree of blocks (a section, a list, a quote) whose rows have a
/// cycle: each type starts afresh under every open part of the one before, unless it is held back for good.
private struct Block<Next: FlowPart>: FlowPart {
  let next: Next

  var content: [any Flow] {
    [Block(next: next), next]
  }
}

private struct LastBlock: FlowPart {
  var content: [any Flow] {
    [LastBlock()]
  }
}

@Test(.timeLimit(.minutes(1))) func fiveTypesThatHoldThemselvesAndTheNextEnd() throws {
  let got = try walked {
    Main(children: [
      Block(next: Block(next: Block(next: Block(next: LastBlock())))), P(children: ["after"]),
    ])
  }
  #expect(got.html == "<main><p>after</p></main>")
  #expect(got.refusals.count == 1, "the render refused \(got.refusals)")
  #expect(got.found.count == 1, "check() found \(got.found)")
}

/// One type for each kind, as `OpenParts` tells parts apart by type.
private func each() -> [any Flow] {
  [SectionBlock(), ListBlock(), QuoteBlock(), TableBlock(), CalloutBlock()]
}

private struct SectionBlock: FlowPart {
  var content: [any Flow] { each() }
}

private struct ListBlock: FlowPart {
  var content: [any Flow] { each() }
}

private struct QuoteBlock: FlowPart {
  var content: [any Flow] { each() }
}

private struct TableBlock: FlowPart {
  var content: [any Flow] { each() }
}

private struct CalloutBlock: FlowPart {
  var content: [any Flow] { each() }
}

@Test(.timeLimit(.minutes(1))) func fiveTypesThatAllHoldOneAnotherEnd() throws {
  let got = try walked { Main(children: [SectionBlock(), P(children: ["after"])]) }
  #expect(got.html == "<main><p>after</p></main>")
  #expect(got.refusals.count == 1, "the render refused \(got.refusals)")
  #expect(got.found.count == 1, "check() found \(got.found)")
}

/// A kit's layout part, which stands at the page's root, in each reply and in the footer.
private struct Stack: FlowPart {
  let children: [any Flow]

  var content: [any Flow] {
    [Div(children: children)]
  }
}

private struct StackedReplies: FlowPart {
  let replies: Int

  var content: [any Flow] {
    [Stack(children: replies == 1 ? ["last"] : [StackedReplies(replies: replies - 1)])]
  }
}

/// What decision 53 costs: the outermost part of a type repeated on the deep path is the page's own, so each later part
/// of that type is left out, and what is of another type is written.
@Test(.timeLimit(.minutes(1))) func aPartOfATypeOpenAroundADeepThreadIsLeftOutAfterIt() throws {
  let got = try walked {
    Stack(children: [
      StackedReplies(replies: 60), Stack(children: ["left out"]), P(children: ["written"]),
      StackedReplies(replies: 1),
    ])
  }
  #expect(got.html.hasSuffix("</div><p>written</p></div>"), "it ends in \(got.html.suffix(60))")
  #expect(!got.html.contains("left out"))
  #expect(got.refusals.count == 1, "the render refused \(got.refusals)")
}
