import Foundation
import Synchronization
import Testing
import TypedHTML

// Decision 31. Each test makes its thread with the stack it names: a test's own thread has 512 KB on macOS and 8 MB
// under glibc, not musl's 128 KB a site deploys with.

/// musl's default thread stack (musl 1.2.5 of the Static Linux SDK 0.1.0, decision 31).
let muslThreadStack = 131_072

/// A thread cannot be stopped from outside, so one that has not ended runs on beside the other tests until the run ends.
struct ThreadDidNotEnd: Error, CustomStringConvertible {
  let stackSize: Int
  let limit: Duration

  var description: String {
    "the thread with a stack of \(stackSize) bytes did not end within \(limit): what it runs never returns, or waits for something that never comes"
  }
}

func onThread<Result: Sendable>(
  stackSize: Int, limit: Duration = .seconds(30), _ body: @escaping @Sendable () -> Result
) throws -> Result {
  let finished = DispatchSemaphore(value: 0)
  let result = Mutex<Result?>(nil)
  let thread = Thread {
    // Outside withLock, whose frame would take of the stack the test gives body.
    let value = body()
    result.withLock { $0 = value }
    finished.signal()
  }
  thread.stackSize = stackSize
  thread.start()
  let end = DispatchTime.now() + .milliseconds(Int(limit / .milliseconds(1)))
  guard finished.wait(timeout: end) == .success, let value = result.withLock({ $0 }) else {
    throw ThreadDidNotEnd(stackSize: stackSize, limit: limit)
  }
  return value
}

@Test func aThreadThatDoesNotEndIsReported() {
  let never = DispatchSemaphore(value: 0)
  let error = #expect(throws: ThreadDidNotEnd.self) {
    try onThread(stackSize: muslThreadStack, limit: .milliseconds(10)) { never.wait() }
  }
  never.signal()
  #expect(
    error?.description.hasPrefix(
      "the thread with a stack of 131072 bytes did not end within 0.01 seconds: ") == true)
}

private let nestedLine: UInt = #line

private func nested(_ depth: Int) -> any Flow {
  var node: any Flow = "leaf"
  for _ in 0..<depth {
    node = Div(children: [node], line: nestedLine)
  }
  return node
}

@Test func theLargePagesRenderAndCheckOnMuslsThreadStack() throws {
  let got = try onThread(stackSize: muslThreadStack) {
    [largePage(), structuredPage(), interactivePage()].map {
      [$0.render().html] + $0.check().map(\.withValue)
    }
  }
  let want = [largePage(), structuredPage(), interactivePage()].map { [$0.render().html] }
  #expect(got == want)
}

/// Freeing is what still recurses: a tree at the nesting cap is built, rendered, checked and freed there.
@Test func aTreeAtTheNestingCapIsBuiltRenderedCheckedAndFreedOnMuslsThreadStack() throws {
  let (rendered, refusals) = try onThread(stackSize: muslThreadStack) {
    let tree = nested(128)
    return (tree.render().html, tree.check().map(\.withValue))
  }
  #expect(
    rendered == String(repeating: "<div>", count: 128) + "leaf"
      + String(repeating: "</div>", count: 128))
  #expect(refusals == [])
}

/// The element whose children hold 128 levels keeps none of them (decision 53), so no tree of elements is taller than
/// the cap, and freeing it fits the thread.
@Test(.timeLimit(.minutes(1))) func anElementPastTheCapKeepsNoChildren() {
  let tree = nested(129)
  #expect(tree.render().html == "<div></div>")
  #expect(
    tree.check().map(\.withValue) == [
      "AcceptanceTests/StackTests.swift:\(nestedLine): div: nested deeper than 128 elements: build the deep levels as a list of siblings; what children: holds is left out"
    ])
}

/// Each element past the cap from the one below is cut, so a tree of any height keeps its top levels.
@Test(.timeLimit(.minutes(1))) func aTreeOfAnyHeightIsFreedOnMuslsThreadStack() throws {
  let (rendered, refusals) = try onThread(stackSize: muslThreadStack) {
    let tree = nested(1_000)
    return (tree.render().html, tree.check().count)
  }
  // Cut at the 129th, 257th, … 897th div from the leaf: the 104 above the last are kept.
  #expect(
    rendered == String(repeating: "<div>", count: 104) + String(repeating: "</div>", count: 104))
  #expect(refusals == 1)
}

/// How deep the elements of `html`, which holds no void element, nest.
private func depth(_ html: String) -> Int {
  var open = 0
  var deepest = 0
  for tag in html.split(separator: "<").dropFirst(html.hasPrefix("<") ? 0 : 1) {
    open += tag.hasPrefix("/") ? -1 : 1
    deepest = max(deepest, open)
  }
  return deepest
}

/// An element of fields nested by each field that holds others: `Div`'s children are the plain case.
/// `cut` is the field left out past the cap: nested through its annotation, a ruby's `Rt` is the one cut here.
private let nestings:
  [(name: String, cut: String, nest: @Sendable (any Phrasing) -> any Phrasing)] = [
    ("video fallback", "fallback:", { Video(resource: .src("/v"), fallback: [$0]) }),
    ("audio fallback", "fallback:", { Audio(resource: .src("/a"), fallback: [$0]) }),
    ("ruby base", "base:", { Ruby(base: [$0], annotation: Rt()) }),
    ("ruby annotation", "children:", { Ruby(base: [], annotation: Rt(children: [$0])) }),
  ]

/// Decision 53: whichever field holds the deep tree, it is refused, and what is kept is the cap and the one level a
/// field that is kept adds, at most. The refusal names the field left out.
@Test(.timeLimit(.minutes(1)), arguments: nestings.map(\.name))
func aTreeNestedThroughAnyFieldIsBounded(name: String) throws {
  let (_, cut, nest) = try #require(nestings.first { $0.name == name })
  let (rendered, refusals) = try onThread(stackSize: muslThreadStack) {
    var tree: any Phrasing = "leaf"
    for _ in 0..<200 { tree = nest(tree) }
    let rendered = tree.render()
    return (rendered.html, rendered.refusals.map(\.rule))
  }
  #expect(depth(rendered) <= 129)
  #expect(!refusals.isEmpty)
  #expect(refusals.allSatisfy { $0.hasSuffix("; what \(cut) holds is left out") }, "\(refusals)")
}

/// The field left out is not always the one that nests: a ruby's annotation is kept, as it cannot be left out.
@Test func aRubyTooDeepThroughItsAnnotationLeavesOutItsBase() {
  var spans: any Phrasing = "leaf"
  for _ in 0..<127 { spans = Span(children: [spans]) }
  let rendered = Ruby(base: ["base"], annotation: Rt(children: [spans])).render()
  #expect(depth(rendered.html) == 129)
  #expect(!rendered.html.contains("base"))
  #expect(rendered.refusals.count == 1)
  #expect(rendered.refusals.first?.rule.hasSuffix("; what base: holds is left out") == true)
}

@Test(.timeLimit(.minutes(1))) func aTreeNestedThroughCaptionsIsBounded() throws {
  let rendered = try onThread(stackSize: muslThreadStack) {
    var tree: any Flow = Div(children: ["leaf"])
    for _ in 0..<200 { tree = Figure(caption: .first(Figcaption(children: [tree]))) }
    return tree.render().html
  }
  #expect(depth(rendered) <= 129)
}

/// A summary or a legend at the cap is kept, and its levels are counted, so the elements around it are cut.
@Test func aDeepSummaryOrLegendIsCounted() {
  var spans: any Phrasing = "leaf"
  for _ in 0..<127 { spans = Span(children: [spans]) }
  let kept: [any Flow] = [
    Details(summary: Summary(children: [spans]), children: ["body"]),
    Fieldset(legend: Legend(children: [spans]), children: ["body"]),
  ]
  for element in kept {
    let html = element.render().html
    #expect(depth(html) == 129)
    #expect(!html.contains("body"))
    #expect(Div(children: [element]).render().html == "<div></div>")
  }
}

/// A video's sources are a level as its other children are: 127 divs, the video and its source are 129.
@Test func aVideosSourcesAreCounted() {
  var tree: any Flow = Video(resource: .sources([MediaSource(src: "/a.mp4")]))
  for _ in 0..<127 { tree = Div(children: [tree], line: nestedLine) }
  let rendered = tree.render()
  #expect(rendered.html == "<div></div>")
  #expect(
    rendered.refusals.map(\.withValue) == [
      "AcceptanceTests/StackTests.swift:\(nestedLine): nested deeper than 128 elements: build the deep levels as a list of siblings; what children: holds is left out"
    ])
}

private struct Comments: FlowPart {
  var content: [any Flow] {
    [Div(children: [Comments()])]
  }
}

@Test(.timeLimit(.minutes(1))) func aPartThatContainsItselfIsRefused() {
  let page = Main(children: [Comments()])
  // main, then a Comments and a div for each level: the 64th div is level 129, written empty.
  #expect(
    page.render().html == "<main>" + String(repeating: "<div>", count: 63) + "<div></div>"
      + String(repeating: "</div>", count: 63) + "</main>")
  let found = page.check().map(\.withValue)
  #expect(found.count == 1, "check() found \(found)")
  #expect(
    found.first?.contains("main (AcceptanceTests/StackTests.swift:") == true,
    "check() found \(found)")
  #expect(
    found.first?.hasSuffix(
      ": nested deeper than 128 elements and parts: Comments contains itself; give its content a case that holds no Comments"
    ) == true, "check() found \(found)")
}

private struct Replies: FlowPart {
  var content: [any Flow] {
    [Replies()]
  }
}

@Test(.timeLimit(.minutes(1))) func aPartWhoseContentIsItselfIsRefusedAtThePart() {
  let part = Replies()
  #expect(part.render().html == "")
  // A part records no line: with no element open, the refusal names the part, at line 0.
  #expect(
    part.check().map(\.withValue) == [
      "Replies:0: Replies > Replies > Replies > … > Replies > Replies > Replies > Replies: nested deeper than 128 elements and parts: Replies contains itself; give its content a case that holds no Replies"
    ])
}

private struct Topic: FlowPart {
  var content: [any Flow] {
    [Article(children: [Reply()])]
  }
}

private struct Reply: FlowPart {
  var content: [any Flow] {
    [P(children: ["Re"]), Topic()]
  }
}

@Test(.timeLimit(.minutes(1))) func twoPartsThatContainEachOtherAreRefusedNamingBoth() {
  let part = Topic()
  #expect(part.render().html.contains("<article><p>Re</p><article></article></article>"))
  let found = part.check().map(\.withValue)
  #expect(found.count == 1, "check() found \(found)")
  #expect(
    found.first?.hasSuffix(
      ": Topic and Reply contain each other; give one's content a case that holds none of them")
      == true, "check() found \(found)")
}

/// A node of a site's own renders what the check cannot see (decision 36): the render writes its built tree whole, and
/// the check refuses nothing it cannot read.
private struct Opaque: Flow {
  func render(into writer: inout HTMLWriter) {
    // Below the test's Div: levels 2 to 129.
    var node: any Flow = Div(children: ["leaf"])
    for _ in 0..<127 {
      node = Div(children: [node])
    }
    node.render(into: &writer)
  }
}

@Test func aDeepTreeTheCheckCannotSeeIsWrittenWhole() {
  let page = Div(children: [Opaque()])
  #expect(
    page.render().html == String(repeating: "<div>", count: 129) + "leaf"
      + String(repeating: "</div>", count: 129))
  #expect(page.check() == [])
}

/// The check counts an element as it enters it, a part a level too: an empty element at level 129, below a part, is
/// refused.
@Test func anEmptyElementPastTheCapIsRefused() {
  var inner: any Flow = Br()
  for _ in 0..<126 {
    inner = Div(children: [inner])
  }
  let tree = Div(children: [Shell(inner: inner)])
  #expect(tree.render().html.contains("<div><br></div>"))
  let found = tree.check().map(\.withValue)
  #expect(found.count == 1, "check() found \(found)")
  #expect(found.first?.contains("> div (AcceptanceTests/StackTests.swift:") == true, "\(found)")
  #expect(found.first?.contains("> br (AcceptanceTests/StackTests.swift:") == true, "\(found)")
}

private struct Shell: FlowPart {
  let inner: any Flow

  var content: [any Flow] {
    [inner]
  }
}

@Test(.timeLimit(.minutes(1))) func aPartMetTwiceOnADeepPathIsNamedAsContainingItself() {
  let found = Shell(inner: Shell(inner: nested(127))).check().map(\.withValue)
  #expect(found.count == 1, "check() found \(found)")
  #expect(
    found.first?.hasSuffix(
      ": Shell contains itself; give its content a case that holds no Shell") == true,
    "check() found \(found)")
}

/// README.md's part that nests by data: each row answers the one before it, a chain far longer than the stack could free
/// were it one of built nodes. Decision 31's cap cuts it.
@Test(.timeLimit(.minutes(1))) func aLongChainOfRowsIsCutAndFreedOnMuslsThreadStack() throws {
  let (rendered, found) = try onThread(stackSize: muslThreadStack) {
    let rows = (0..<100_000).map { ReplyRow(id: $0, text: "\($0)") }
    let answers = Dictionary(uniqueKeysWithValues: rows.dropFirst().map { ($0.id - 1, [$0]) })
    let page = Main(children: [
      ReplyThread(reply: rows[0], answers: answers), P(children: ["after"]),
    ])
    return (page.render(), page.check().map(\.withValue))
  }
  // main, then a part and an article for each row: the 64th article is level 129.
  #expect(
    rendered.html == "<main>" + (0..<64).map { "<article><p>\($0)</p>" }.joined()
      + String(repeating: "</article>", count: 64) + "<p>after</p></main>")
  #expect(rendered.refusals.count == 1, "the render refused \(rendered.refusals)")
  #expect(found.count == 1, "check() found \(found)")
  #expect(found.first?.contains("ReplyThread contains itself") == true, "check() found \(found)")
}
