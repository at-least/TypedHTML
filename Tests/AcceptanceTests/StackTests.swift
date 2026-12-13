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
        [$0.render()] + $0.check().map(\.description)
      }
    }, "the thread's result")
  let want = [largePage(), structuredPage(), interactivePage()].map { [$0.render()] }
  #expect(got == want)
}

/// Freeing is what still recurses: a tree at the nesting cap is built, rendered, checked and freed there.
@Test func aTreeAtTheNestingCapIsBuiltRenderedCheckedAndFreedOnMuslsThreadStack() throws {
  let (rendered, refusals) = try #require(
    onThread(stackSize: muslThreadStack) {
      let tree = nested(128)
      return (tree.render(), tree.check().map(\.description))
    }, "the thread's result")
  #expect(
    rendered == String(repeating: "<div>", count: 128) + "leaf"
      + String(repeating: "</div>", count: 128))
  #expect(refusals == [])
}

/// Its elements were built, so they end: the render writes them whole (decision 53).
@Test(.timeLimit(.minutes(1))) func aTreeOneLevelPastTheCapIsRefusedAndRenderedWhole() {
  let tree = nested(129)
  #expect(
    tree.render() == String(repeating: "<div>", count: 129) + "leaf"
      + String(repeating: "</div>", count: 129))
  let found = tree.check().map(\.description)
  #expect(found.count == 1, "check() found \(found)")
  #expect(
    found.first?.hasPrefix(
      "AcceptanceTests/StackTests.swift:\(nestedLine): div (AcceptanceTests/StackTests.swift:\(nestedLine)) > "
    ) == true, "check() found \(found)")
  #expect(
    found.first?.hasSuffix(
      ": nested deeper than 128 elements and parts: a page nests tens of elements: build the deep levels as a list of siblings"
    ) == true, "check() found \(found)")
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
    page.render() == "<main>" + String(repeating: "<div>", count: 63) + "<div></div>"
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
  #expect(part.render() == "")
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
  #expect(part.render().contains("<article><p>Re</p><article></article></article>"))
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
    page.render() == String(repeating: "<div>", count: 129) + "leaf"
      + String(repeating: "</div>", count: 129))
  #expect(page.check() == [])
}

/// The check counts an element as it enters it, the render one whose end tag waits on its children: an empty
/// element at level 129 is refused by the check alone.
@Test func anEmptyElementPastTheCapIsRefusedByTheCheckAlone() {
  var tree: any Flow = Br()
  for _ in 0..<128 {
    tree = Div(children: [tree])
  }
  #expect(tree.render().contains("<div><br></div>"))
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
  let found = Shell(inner: Shell(inner: nested(130))).check().map(\.description)
  #expect(found.count == 1, "check() found \(found)")
  #expect(
    found.first?.hasSuffix(
      ": Shell contains itself; give its content a case that holds no Shell") == true,
    "check() found \(found)")
}
