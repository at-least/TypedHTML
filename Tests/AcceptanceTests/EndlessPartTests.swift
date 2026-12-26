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

/// The render and the check left out parts of other types below the cap, or told of them in another order.
private struct ToldApart: Error {
  let byRender: [String]
  let byCheck: [String]
}

/// Each page is held too to the types whose parts were left out below the cap: it throws `ToldApart` where the render and
/// the check do not tell of the same, in one order.
private func walked(_ page: @escaping @Sendable () -> any Node) throws -> Walked {
  let (got, told) = try onThread(stackSize: 524_288, limit: .seconds(10)) {
    let rendered = page().render()
    let found = page().check()
    return (
      Walked(
        html: rendered.html, refusals: rendered.refusals.map(\.withValue),
        found: found.map(\.withValue)),
      ToldApart(
        byRender: rendered.refusals.filter { $0.rule == leftOutBelowTheCap }.map(\.fileID),
        byCheck: found.filter { $0.rule == leftOutBelowTheCap }.map { typeAtTheEnd(of: $0.path) })
    )
  }
  guard told.byRender == told.byCheck else { throw told }
  return got
}

private func typeAtTheEnd(of path: String) -> String {
  path.split(separator: " > ").last.map(String.init) ?? ""
}

private let leftOutBelowTheCap =
  "parts of this type no deeper than 128 elements and parts are left out too, as the type is repeated on a path nested deeper"

private let leftOut =
  leftOutBelowTheCap
  + ": mend that path as its own refusal says, and give the part that lays out the page and the one in each level of the data types of their own"

private func pastTheCap(_ part: String) -> String {
  "\(part):0: nested deeper than 128 elements and parts: check() names the path; build the deep levels as a list of siblings, and give a part that contains itself a case that holds none of it"
}

private struct Twice: FlowPart {
  var content: [any Flow] {
    [Twice(), Twice()]
  }
}

@Test(.timeLimit(.minutes(1))) func aPartThatHoldsItselfTwiceEndsWithTwoRefusals() throws {
  #expect(
    try walked { Twice() }
      == Walked(
        html: "", refusals: [pastTheCap("Twice"), "Twice:0: " + leftOut],
        found: [
          "Twice:0: Twice > Twice > Twice > … > Twice > Twice > Twice > Twice: nested deeper than 128 elements and parts: Twice contains itself; give its content a case that holds no Twice",
          "Twice:0: Twice > Twice > Twice > … > Twice > Twice > Twice > Twice: " + leftOut,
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
  #expect(got.refusals == [pastTheCap("TwicePhrasing"), "TwicePhrasing:0: " + leftOut])
  #expect(got.found.count == 2, "check() found \(got.found)")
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
  #expect(
    got.refusals == [
      pastTheCap("Pong"), "Ping:0: " + leftOut, "Pong:0: " + leftOut,
    ])
  #expect(got.found.count == 3, "check() found \(got.found)")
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
  #expect(
    got.refusals == [
      pastTheCap("Thread"), "Answers:0: " + leftOut, "Message:0: " + leftOut,
      "Thread:0: " + leftOut,
    ])
  #expect(got.found.count == 4, "check() found \(got.found)")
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
  #expect(got.refusals == [pastTheCap("Answer"), "Answer:0: " + leftOut])
  #expect(got.found.count == 3, "check() found \(got.found)")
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
/// written down to the cap, as those before it, and no thread after it is, of which a refusal of its own tells.
@Test(.timeLimit(.minutes(1))) func theThreadsAfterTheSixteenthTooDeepAreLeftOut() throws {
  let got = try walked {
    Main(children: (0..<20).flatMap { _ in [LinkedThread(replies: 70), LinkedThread(replies: 1)] })
  }
  let cut = String(repeating: "<div>", count: 64) + String(repeating: "</div>", count: 64)
  let whole = #"<div><a href="/"></a></div>"#
  #expect(
    got.html == "<main>" + String(repeating: cut + whole, count: 15) + cut + "</main>")
  #expect(got.refusals == [pastTheCap("LinkedThread"), "LinkedThread:0: " + leftOut])
  #expect(got.found.count == 2 + 15, "check() found \(got.found)")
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
  #expect(
    got.refusals == [pastTheCap("Block<Block<Block<Block<LastBlock>>>>")]
      + [
        "Block<LastBlock>", "Block<Block<LastBlock>>", "Block<Block<Block<LastBlock>>>",
      ].map { $0 + ":0: " + leftOut })
  #expect(got.found.count == 4, "check() found \(got.found)")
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
  #expect(
    got.refusals == [pastTheCap("SectionBlock")]
      + [
        "SectionBlock", "QuoteBlock", "TableBlock", "CalloutBlock", "ListBlock",
      ].map { $0 + ":0: " + leftOut })
  #expect(got.found.count == 6, "check() found \(got.found)")
}

/// A kit's layout part, which stands at the page's root, in each reply and in the footer.
private let stackLine: UInt = #line + 5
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
/// of that type is left out, and what is of another type is written. One refusal more tells of the type.
@Test(.timeLimit(.minutes(1))) func aPartOfATypeOpenAroundADeepThreadIsLeftOutAfterItAndTold()
  throws
{
  let got = try walked {
    Stack(children: [
      StackedReplies(replies: 60), P(children: ["written"]),
      Stack(children: [Form(action: "/reply", children: ["the reply form"])]),
      StackedReplies(replies: 1),
      Stack(children: [Footer(children: ["the footer"])]),
    ])
  }
  #expect(got.html.hasSuffix("</div><p>written</p></div>"), "it ends in \(got.html.suffix(60))")
  #expect(!got.html.contains("the reply form"))
  #expect(!got.html.contains("the footer"))
  #expect(got.refusals == [pastTheCap("StackedReplies"), "Stack:0: " + leftOut])
  let site = "AcceptanceTests/EndlessPartTests.swift:\(stackLine)"
  #expect(got.found.count == 2, "check() found \(got.found)")
  #expect(got.found.last == "\(site): Stack > div (\(site)) > Stack: \(leftOut)")
}

private struct Card: FlowPart {
  let children: [any Flow]

  var content: [any Flow] {
    [Section(children: children)]
  }
}

private struct CardedReplies: FlowPart {
  let replies: Int

  var content: [any Flow] {
    [
      Stack(children: [
        Card(children: replies == 1 ? ["last"] : [CardedReplies(replies: replies - 1)])
      ])
    ]
  }
}

@Test(.timeLimit(.minutes(1))) func twoTypesLeftOutAfterADeepThreadAreEachToldOnce() throws {
  let got = try walked {
    Stack(children: [
      Card(children: [
        CardedReplies(replies: 60), Card(children: ["left out"]), Card(children: ["left out"]),
      ]),
      Stack(children: ["left out"]), Card(children: ["written"]), Stack(children: ["left out"]),
    ])
  }
  #expect(!got.html.contains("left out"))
  #expect(got.html.hasSuffix("</section><section>written</section></div>"))
  #expect(got.refusals.count == 3, "the render refused \(got.refusals)")
  #expect(got.refusals.suffix(2) == ["Card:0: " + leftOut, "Stack:0: " + leftOut])
  #expect(got.found.count == 3, "check() found \(got.found)")
}

/// A thread whose reply at `forkedAt` has two answers, and each other one.
private struct Forked: FlowPart {
  let level: Int
  let forkedAt: Int

  var content: [any Flow] {
    let answer = Forked(level: level + 1, forkedAt: forkedAt)
    return [Div(children: level == forkedAt ? [answer, answer] : [answer])]
  }
}

/// The second of two replies past the cap is held back, and would be cut by the cap if it were not: the one refusal of
/// the cap tells of both. Of two a level higher, the second stands within the cap.
@Test(.timeLimit(.minutes(1))) func aDeepThreadAloneIsToldOnceUnlessItsForkIsWithinTheCap() throws {
  let cut = try walked { Forked(level: 1, forkedAt: 64) }
  #expect(cut.refusals == [pastTheCap("Forked")])
  #expect(cut.found.count == 1, "check() found \(cut.found)")
  let heldBack = try walked { Forked(level: 1, forkedAt: 63) }
  #expect(heldBack.refusals == [pastTheCap("Forked"), "Forked:0: " + leftOut])
  #expect(heldBack.found.count == 2, "check() found \(heldBack.found)")
}

/// An empty part writes nothing, so nothing of it is left out.
@Test(.timeLimit(.minutes(1))) func anEmptyPartOfATypeHeldBackIsNotToldOf() throws {
  let got = try walked { Slot(replies: 70, after: [Slot(replies: 0)]) }
  #expect(got.refusals == [pastTheCap("Slot")])
  #expect(got.found.count == 1, "check() found \(got.found)")
}

private struct Slot: FlowPart {
  let replies: Int
  var after: [any Flow] = []

  var content: [any Flow] {
    replies == 0 ? [] : [Div(children: [Slot(replies: replies - 1)] + after)]
  }
}
