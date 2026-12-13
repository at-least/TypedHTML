import Foundation
import Testing
import TypedHTML

// Decision 31. Each test makes its thread with the stack it names: a test's own thread has 512 KB on macOS and 8 MB
// under glibc, not musl's 128 KB a site deploys with.

/// musl's default thread stack (musl 1.2.5 of the Static Linux SDK 0.1.0, decision 31).
let muslThreadStack = 131_072

/// nil when the thread ended without a result.
func onThread<Result: Sendable>(stackSize: Int, _ body: @escaping @Sendable () -> Result) -> Result?
{
  let finished = DispatchSemaphore(value: 0)
  let box = ResultBox<Result>()
  let thread = Thread {
    box.value = body()
    finished.signal()
  }
  thread.stackSize = stackSize
  thread.start()
  finished.wait()
  return box.value
}

/// Unchecked: written before the semaphore is signalled, read after it is waited on.
private final class ResultBox<Value>: @unchecked Sendable {
  var value: Value?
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
  let got = try #require(
    onThread(stackSize: muslThreadStack) {
      [largePage(), structuredPage(), interactivePage()].map {
        [$0.render().html] + $0.check().map(\.description)
      }
    }, "the thread's result")
  let want = [largePage(), structuredPage(), interactivePage()].map { [$0.render().html] }
  #expect(got == want)
}

/// Freeing is what still recurses: a tree at the nesting cap is built, rendered, checked and freed there.
@Test func aTreeAtTheNestingCapIsBuiltRenderedCheckedAndFreedOnMuslsThreadStack() throws {
  let (rendered, refusals) = try #require(
    onThread(stackSize: muslThreadStack) {
      let tree = nested(128)
      return (tree.render().html, tree.check().map(\.description))
    }, "the thread's result")
  #expect(
    rendered == String(repeating: "<div>", count: 128) + "leaf"
      + String(repeating: "</div>", count: 128))
  #expect(refusals == [])
}

/// The element whose children hold 128 levels keeps none of them (decision 53), so no tree a page holds is taller than
/// the cap, and freeing it fits the thread.
@Test(.timeLimit(.minutes(1))) func anElementPastTheCapKeepsNoChildren() {
  let tree = nested(129)
  #expect(tree.render().html == "<div></div>")
  #expect(
    tree.check().map(\.description) == [
      "AcceptanceTests/StackTests.swift:\(nestedLine): div: nested deeper than 128 elements: build the deep levels as a list of siblings; its children are left out"
    ])
}

/// Each element past the cap from the one below is cut, so a tree of any height keeps its top levels.
@Test(.timeLimit(.minutes(1))) func aTreeOfAnyHeightIsFreedOnMuslsThreadStack() throws {
  let (rendered, refusals) = try #require(
    onThread(stackSize: muslThreadStack) {
      let tree = nested(1_000)
      return (tree.render().html, tree.check().count)
    }, "the thread's result")
  // Cut at the 129th, 257th, … 897th div from the leaf: the 104 above the last are kept.
  #expect(
    rendered == String(repeating: "<div>", count: 104) + String(repeating: "</div>", count: 104))
  #expect(refusals == 1)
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
  let found = page.check().map(\.description)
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
    part.check().map(\.description) == [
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
  let found = part.check().map(\.description)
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
  let found = tree.check().map(\.description)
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
  let found = Shell(inner: Shell(inner: nested(127))).check().map(\.description)
  #expect(found.count == 1, "check() found \(found)")
  #expect(
    found.first?.hasSuffix(
      ": Shell contains itself; give its content a case that holds no Shell") == true,
    "check() found \(found)")
}
