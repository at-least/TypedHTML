import Foundation
import Synchronization
import Testing
import TypedHTML

// Decision 31. Each test makes its thread with the stack it names: a test's own thread has 512 KB on macOS and 8 MB
// under glibc, not musl's 128 KB.

/// musl's default thread stack (musl 1.2.5 of the Static Linux SDK 0.1.0, decision 31): the smallest a site may run on,
/// as one that deploys by that SDK does, and so what the nesting cap and the frame budgets are set by.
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

/// How deep the elements of `html` nest, whose void elements are `meta` alone.
private func depth(_ html: String) -> Int {
  elements(in: html).deepest
}

/// The most elements of `html` open at one place, and those open at its end.
private func elements(in html: String) -> (deepest: Int, open: Int) {
  var open = 0
  var deepest = 0
  for tag in html.split(separator: "<").dropFirst(html.hasPrefix("<") ? 0 : 1)
  where !tag.hasPrefix("!") && !tag.hasPrefix("meta") {
    open += tag.hasPrefix("/") ? -1 : 1
    deepest = max(deepest, open)
  }
  return (deepest, open)
}

/// A tree of one element nested by one field, which an init has to count.
private struct Nesting: Sendable {
  /// The field as the element's `Storage` declares it, which `eachFieldThatHoldsNodesIsNestedThroughOrFlat` compares.
  let field: String
  /// Which of the field's forms, where it has more than one.
  let form: String
  /// The field left out past the cap: nested through a field that is kept, as a ruby's annotation, one further in.
  let cut: String
  /// How deep the deepest of its trees is written. 128 where a level of the nest ends there; 129 where the element at
  /// 129 has no children to leave out but a field that is kept; less where the whole nest is left out at 129.
  let deepest: Int
  let tree: @Sendable (_ count: Int) -> any Node
  /// One level of the nest around a part, as that part's own content.
  let around: @Sendable (NestedPart) -> any Flow

  init(
    _ field: String, _ form: String = "", cut: String = "children:", deepest: Int,
    nest: @escaping @Sendable (any Flow) -> any Flow
  ) {
    self.init(
      field, form, cut: cut, deepest: deepest,
      tree: { count in (0..<count).reduce("leaf") { tree, _ in nest(tree) } },
      around: { nest($0) })
  }

  init(
    _ field: String, cut: String = "children:", deepest: Int,
    phrasing nest: @escaping @Sendable (any Phrasing) -> any Phrasing
  ) {
    self.init(
      field, "", cut: cut, deepest: deepest,
      tree: { count in (0..<count).reduce("leaf") { tree, _ in nest(tree) } },
      around: { nest($0) })
  }

  init(
    _ field: String, deepest: Int,
    svg nest: @escaping @Sendable (any SVGContent) -> any SVGContent
  ) {
    self.init(
      field, "", cut: "children:", deepest: deepest,
      tree: { count in (0..<count).reduce(G()) { tree, _ in nest(tree) } },
      around: { SVG(children: [nest($0)]) })
  }

  private init(
    _ field: String, _ form: String, cut: String, deepest: Int,
    tree: @escaping @Sendable (_ count: Int) -> any Node,
    around: @escaping @Sendable (NestedPart) -> any Flow
  ) {
    self.field = field
    self.form = form
    self.cut = cut
    self.deepest = deepest
    self.tree = tree
    self.around = around
  }
}

/// A part that holds the next of `count` through the field of one nesting, and the last of them a text. Phrasing and an
/// SVG's content as well, so that it stands in each field.
private struct NestedPart: FlowPart, Phrasing, SVGContent {
  let count: Int
  let around: @Sendable (NestedPart) -> any Flow

  var content: [any Flow] {
    [count == 0 ? "leaf" : around(NestedPart(count: count - 1, around: around))]
  }
}

/// A table with each of its other fields given, which stand before and after the one that nests.
private func wholeTable(
  caption: Caption = Caption(children: []), head: Thead = Thead(rows: []),
  rows: TableRows = .rows([]), foot: Tfoot = Tfoot(rows: [])
) -> Table {
  Table(caption: caption, head: head, rows: rows, foot: foot)
}

/// The fields of any content, and those a tree of replies nests by: a list, a description list, a table.
private let nestings: [Nesting] = [
  Nesting("children: [any Flow]", deepest: 128) { Div(children: [$0]) },
  Nesting("children: [any Phrasing]", deepest: 128, phrasing: { Span(children: [$0]) }),
  Nesting("children: [any PhrasingOrHeading]", deepest: 129) {
    Details(summary: Summary(children: [Template(children: [$0])]))
  },
  Nesting("children: [any Node]", deepest: 128) { Template(children: [$0]) },
  Nesting("children: [any SVGContent]", deepest: 128, svg: { G(children: [$0]) }),
  Nesting("items: [Li]", deepest: 128) { Ul(items: [Li(children: [$0])]) },
  Nesting("groups: DlGroups", ".bare, a detail", deepest: 128) {
    Dl(groups: .bare([DlGroup(term: Dt(children: []), detail: Dd(children: [$0]))]))
  },
  Nesting("groups: DlGroups", ".bare, a term", deepest: 128) {
    Dl(groups: .bare([DlGroup(term: Dt(children: [$0]), detail: Dd(children: []))]))
  },
  Nesting("group: DlGroup", "in .divs", deepest: 129) {
    Dl(
      groups: .divs([
        DlDiv(group: DlGroup(term: Dt(children: []), detail: Dd(children: [$0])))
      ]))
  },
  Nesting("rows: TableRows", ".rows", deepest: 129) {
    wholeTable(rows: .rows([Tr(cells: [Td(children: [$0])])]))
  },
  Nesting("rows: [Tr]", "in .bodies", deepest: 128) {
    wholeTable(rows: .bodies([Tbody(rows: [Tr(cells: [Td(children: [$0])])])]))
  },
  Nesting("cells: [any TableCell]", "a Th", deepest: 129) {
    wholeTable(rows: .rows([Tr(cells: [Th(children: [$0])])]))
  },
]

/// The fields of one element.
private let nestingsByOneElement: [Nesting] = [
  Nesting("head: Thead?", deepest: 128) {
    wholeTable(head: Thead(rows: [Tr(cells: [Td(children: [$0])])]))
  },
  Nesting("foot: Tfoot?", deepest: 128) {
    wholeTable(foot: Tfoot(rows: [Tr(cells: [Td(children: [$0])])]))
  },
  Nesting("caption: Caption?", deepest: 128) {
    wholeTable(caption: Caption(children: [$0]))
  },
  Nesting("caption: FigureCaption?", ".first", deepest: 128) {
    Figure(caption: .first(Figcaption(children: [$0])))
  },
  Nesting("caption: FigureCaption?", ".last", deepest: 128) {
    Figure(caption: .last(Figcaption(children: [$0])))
  },
  Nesting("summary: Summary", deepest: 129) {
    Details(summary: Summary(children: [Template(children: [$0])]))
  },
  Nesting("legend: Legend?", deepest: 129) {
    Fieldset(legend: Legend(children: [Template(children: [$0])]))
  },
  Nesting(
    "fallback: [any Phrasing]", cut: "fallback:", deepest: 128,
    phrasing: {
      Video(resource: .src("/v"), fallback: [$0])
    }),
  Nesting(
    "base: [any Phrasing]", cut: "base:", deepest: 128,
    phrasing: {
      Ruby(base: [$0], annotation: Rt())
    }),
  Nesting(
    "annotation: Rt", deepest: 128,
    phrasing: {
      Ruby(base: [], annotation: Rt(children: [$0]))
    }),
]

/// The fields of a heading's group and of a whole page, which a template takes anywhere.
private let nestingsInATemplate: [Nesting] = [
  Nesting("before: [P]", deepest: 129) {
    Hgroup(before: [P(children: [Template(children: [$0])])], heading: H2(children: []))
  },
  Nesting("heading: any Heading", deepest: 129) {
    Hgroup(heading: H2(children: [Template(children: [$0])]))
  },
  Nesting("after: [P]", deepest: 129) {
    Hgroup(heading: H2(children: []), after: [P(children: [Template(children: [$0])])])
  },
  Nesting("body: Body", deepest: 127) {
    Template(children: [
      Document(lang: "en", head: Head(title: "x"), body: Body(children: [$0]))
    ])
  },
  Nesting("head: Head", deepest: 128) {
    Template(children: [
      Document(
        lang: "en", head: Head(title: "x", children: [Template(children: [$0])]), body: Body())
    ])
  },
  Nesting("children: [any Metadata]", deepest: 126) {
    Template(children: [Head(title: "x", children: [Template(children: [$0])])])
  },
]

private let everyNesting = nestings + nestingsByOneElement + nestingsInATemplate

/// The fields whose elements hold no other: a void element's, an option's or an `Rp`'s text, and an optgroup's options.
private let flatFields: Set<String> = [
  "cols: [Col]", "colgroups: [Colgroup]", "img: Img", "options: [Option]",
  "options: [any SelectOption]", "parentheses: RubyParentheses?", "resource: MediaResource",
  "sources: [ImageSource]", "tracks: [Track]",
]

/// Decision 53: whichever field holds the deep tree, its levels are counted, so it is cut and refused, and what is kept
/// is the cap and the one level or few that a field that is kept adds. The refusal names the field left out. The trees
/// go so little past the cap that one not cut is still freed on the thread, and fails here.
@Test(.timeLimit(.minutes(1)), arguments: everyNesting.indices)
func aTreeNestedThroughAnyFieldIsBounded(index: Int) throws {
  let nesting = everyNesting[index]
  let (deepest, refusals) = try onThread(stackSize: muslThreadStack) {
    let levels = depth(nesting.tree(2).render().html) - depth(nesting.tree(1).render().html)
    let trees = (1...(160 / levels)).map { nesting.tree($0).render() }
    return (trees.map { depth($0.html) }.max(), trees.last?.refusals.map(\.rule) ?? [])
  }
  #expect(deepest == nesting.deepest, "\(nesting.field) \(nesting.form)")
  #expect(!refusals.isEmpty, "\(nesting.field) \(nesting.form)")
  #expect(
    refusals.allSatisfy { $0.hasSuffix("; what \(nesting.cut) holds is left out") },
    "\(nesting.field) \(nesting.form): \(refusals)")
}

/// The nesting refusals of the render and of `check()`, and whether the page's innermost text is written.
private struct Cut: Equatable, Sendable {
  let rendered: Int
  let checked: Int
  let isWhole: Bool

  init(_ page: any Node) {
    func nesting(_ refusals: [Refusal]) -> Int {
      refusals.count { $0.rule.hasPrefix("nested deeper than 128 elements and parts") }
    }
    let written = page.render()
    rendered = nesting(written.refusals)
    checked = nesting(page.check())
    isWhole = written.html.contains("leaf")
  }

  private init(_ refusals: Int, isWhole: Bool) {
    rendered = refusals
    checked = refusals
    self.isWhole = isWhole
  }

  static let none = Cut(0, isWhole: true)
  static let innermost = Cut(1, isWhole: false)
}

/// Decision 53: the render and the check count the same elements open around a part, those whose start tag is written
/// and whose end tag is not, whatever the element around it writes after the field it stands in. The innermost part
/// stands at the cap, where neither refuses it, and with one element more around the tree, where both do.
@Test(.timeLimit(.minutes(1)), arguments: everyNesting.indices)
func thePartsThroughAnyFieldAreCutByTheRenderAndTheCheckAtOneDepth(index: Int) throws {
  let nesting = everyNesting[index]
  let (atTheCap, pastIt) = try onThread(stackSize: 524_288) {
    let one = NestedPart(count: 1, around: nesting.around).render().html
    let levels = elements(in: one.components(separatedBy: "leaf")[0]).open + 1
    let count = 127 / levels
    func page(elementsAround: Int) -> any Node {
      (0..<elementsAround).reduce(NestedPart(count: count, around: nesting.around) as any Flow) {
        tree, _ in Div(children: [tree])
      }
    }
    let elementsAround = 127 - count * levels
    return (
      Cut(page(elementsAround: elementsAround)), Cut(page(elementsAround: elementsAround + 1))
    )
  }
  #expect(atTheCap == .none, "\(nesting.field) \(nesting.form)")
  #expect(pastIt == .innermost, "\(nesting.field) \(nesting.form)")
}

/// A node of a site's own that writes two nodes of the library's by itself, one after the other.
private struct Pair: Flow {
  let first: any Flow
  let second: any Flow

  func render(into writer: inout HTMLWriter) {
    first.render(into: &writer)
    second.render(into: &writer)
  }
}

/// What the second writes is not open around the first, an element or a part.
@Test func whatASitesNodeWritesAfterANodeIsNotCountedAroundIt() {
  let leaf = Shell(inner: "leaf")
  for (first, second) in [
    (Div(children: [leaf]), Div(children: ["after"])), (Shell(inner: leaf), Shell(inner: "after")),
  ] as [(any Flow, any Flow)] {
    var tree: any Flow = Pair(first: first, second: second)
    for _ in 0..<126 { tree = Div(children: [tree]) }
    let rendered = tree.render()
    #expect(rendered.refusals == [])
    #expect(rendered.html.contains("leaf"))
    #expect(rendered.html.contains("after"))
    let deeper = Div(children: [tree]).render()
    #expect(deeper.refusals.count == 1)
    #expect(!deeper.html.contains("leaf"))
    #expect(deeper.html.contains("after"))
  }
}

/// Each field a generated element walks nodes of, as its `Storage` declares it.
private func fieldsThatHoldNodes(in source: String) throws -> Set<String> {
  var fields: Set<String> = []
  for storage in source.components(separatedBy: "\n  final class Storage: Sendable {\n").dropFirst()
  {
    let lines = storage.components(separatedBy: "\n  }\n")[0].components(separatedBy: "\n")
    let walk = lines.drop { !$0.hasPrefix("    func walk(") }
    for line in walk {
      let name = line.firstMatch(
        of:
          /(?:visitAll|visit)\((\w+)\)|for child in (\w+) |^ +(\w+)\??\.walk(?:Before|After)?\(&walker\)/
      )
      guard let found = name.flatMap({ $0.output.1 ?? $0.output.2 ?? $0.output.3 }),
        found != "child"
      else { continue }
      let declaration = lines.first { $0.hasPrefix("    let \(found): ") }
      fields.insert(String(try #require(declaration, "\(found) is no field").dropFirst(8)))
    }
  }
  return fields
}

/// A field the generator comes to write is nested through above, or named as one that holds no tree.
@Test func eachFieldThatHoldsNodesIsNestedThroughOrFlat() throws {
  let library =
    URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().path + "/Sources/TypedHTML/"
  let fields = try ["Elements.generated.swift", "SVG.generated.swift"].map {
    try fieldsThatHoldNodes(in: String(contentsOfFile: library + $0, encoding: .utf8))
  }.reduce(into: Set()) { $0.formUnion($1) }
  let nested = Set(everyNesting.map(\.field))
  #expect(nested.isDisjoint(with: flatFields))
  #expect(fields.sorted() == nested.union(flatFields).sorted())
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
