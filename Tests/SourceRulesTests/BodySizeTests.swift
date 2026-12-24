import Foundation
import SourceRules
import Testing

// Decision 40.

private func sizes(_ source: String) -> [String] {
  lint([(path: "Page.swift", text: source)], partSources: [], printsCounts: true, target: nil)
    .output.filter { !$0.hasPrefix("typedhtml-lint: ") }
}

private func refusals(_ source: String, others: [(path: String, text: String)] = []) -> [String] {
  lint(
    [(path: "Page.swift", text: source)] + others, partSources: [], printsCounts: false,
    target: nil
  ).findings
}

/// A `{` opens a closure, a body of its own named for the body around it, unless it follows what opens a declaration's
/// body or a block: a keyword written as a member or an accessor's word used as a name opens neither, and a property
/// opens its body only on its own line.
@Test(arguments: [
  (
    "func table(rows: [String]) -> Table {\n  Table(rows: .rows(rows.map { row in\n    Tr(cells: [Td(children: [Text(row)]), Td(children: [])])\n  }))\n}",
    ["Page.swift:2: a closure in table: 3", "Page.swift:1: table: 1"]
  ),
  (
    "func f(rows: [[Int]]) {\n  _ = rows.map { $0.map { _ in Hr() } }\n}",
    ["Page.swift:2: a closure in f: 1"]
  ),
  ("run { Hr() }", ["Page.swift:1: a closure in the file: 1"]),
  ("func f(x: Kit) {\n  _ = x.do { Hr() }\n}", ["Page.swift:2: a closure in f: 1"]),
  ("func f(get: Int) {\n  _ = get\n  run { Hr() }\n}", ["Page.swift:3: a closure in f: 1"]),
  ("func f() {\n  let x: Int\n  run { Hr() }\n}", ["Page.swift:3: a closure in f: 1"]),
])
func aClosureIsABodyOfItsOwn(source: String, want: [String]) {
  #expect(sizes(source) == want)
}

@Test func aKeywordAsALabelIsALabel() {
  let source = """
    func icon(class: [Class] = [], rows: [ID]) -> SVG {
      _ = Label(for: rows[0], children: rows.map { _ in Br() })
      return SVG(class: `class`, children: [Path(d: "M0 0")])
    }
    """
  #expect(sizes(source) == ["Page.swift:1: icon: 3", "Page.swift:2: a closure in icon: 1"])
}

/// A label before the parameter's own name is one too, and leaves the function's body its name.
@Test func aKeywordLabellingAParameterIsALabel() {
  let source = """
    func badge(class classes: [Class], for items: [Int]) -> Div { Div(children: []) }
    func other(in box: Int, init first: Int) -> Div { Div(children: []) }
    """
  #expect(sizes(source) == ["Page.swift:1: badge: 1", "Page.swift:2: other: 1"])
}

/// A `class:` or a variable named `actor` starts no declaration, so the elements after it still count in the stored
/// value's body.
@Test(arguments: ["class: [\"card\"], children: [Hr(), Hr()]", "children: [actor, Hr(), Hr()]"])
func aStoredValuesBodyRunsPastAKeywordThatStartsNoDeclaration(arguments: String) {
  #expect(sizes("let page = Div(\(arguments))\n") == ["Page.swift:1: page: 3"])
}

@Test func aBlockBelongsToTheBodyAroundIt() {
  let source = """
    func f(a: Int?, items: [Int]) -> [any Flow] {
      var out: [any Flow] = [Div(children: [])]
      if let a, let b = Optional(a), b > 0 {
        out.append(P(children: []))
      } else if a == nil {
        out.append(Hr())
      }
      for item in items where item > 0 {
        switch item {
        case 1: out.append(Br())
        default: break
        }
      }
      guard let first = items.first(where: { _ = Br(); return $0 > 1 }) else { return out }
      do { out.append(Span(children: [])) } catch {}
      return out + [Em(children: [])]
    }
    """
  #expect(sizes(source) == ["Page.swift:1: f: 6", "Page.swift:14: a closure in f: 1"])
}

/// A closure inside a head, a statement's or a function's own, leaves the block after it to the body it is of.
@Test func aClosureInAHeadLeavesItsBlockToTheBodyAroundIt() {
  let source = """
    func page(items: [Int], kept: (Int) -> Bool = { $0 > 0 }) -> [any Flow] {
      if items.contains(where: { $0 > 0 }) { return [Hr()] }
      while next(items.map { $0 + 1 }) { out.append(Hr()) }
      return [Hr()]
    }
    """
  #expect(
    sizes(source).filter { !$0.contains("a closure in") } == ["Page.swift:1: page: 3"])
}

/// A word that opens no block leaves the closure after it a closure: the `while` that ends a `repeat`, whose condition
/// may hold one of its own, and a variable named as the type keyword `actor`, which Swift takes for a name.
@Test(arguments: [
  "repeat { n += 1 } while rows.contains(where: { $0 == n })",
  "repeat {\n n += 1\n }\n while rows.contains(where: { $0 == n })",
  "let actor = actors.first(where: { $0.lead })",
  "let lead = actor as Lead",
  "let isLead = actor is Lead",
  "let lead = actor",
])
func aWordThatOpensNoBlockLeavesTheClosureAfterIt(statement: String) {
  let source =
    "func list() -> [Li] {\n \(statement)\n return rows.map { _ in Li(children: [Hr()]) }\n}"
  #expect(sizes(source).map { $0.drop { $0 != " " } } == [" a closure in list: 2"])
}

/// So is a closure given to what the line below a variable named `actor` calls.
@Test func aClosureBelowAVariableNamedActorIsABodyOfItsOwn() {
  let source = "func list() {\n let lead = actor\n render { Li(children: [Hr()]) }\n}"
  #expect(sizes(source) == ["Page.swift:3: a closure in list: 2"])
}

/// The closure in a closure whose parameter is named `actor` is a body of its own.
@Test func aClosureTakingAnActorLeavesTheOneInItAClosure() {
  let source = """
    func list() -> [[any Flow]] {
      cast.map { actor in [Hr()] + actor.films.map { film in Br() } }
    }
    """
  #expect(
    sizes(source) == [
      "Page.swift:2: a closure in list: 1", "Page.swift:2: a closure in list: 1",
    ])
}

@Test func eachDeclarationIsItsBody() {
  let source = """
    let banner = Div(children: [P(children: [])])
    struct Page {
      let id: ID
      static let rule = Hr()
      var body: Main {
        get { Main(children: [Div(children: [])]) }
      }
      var title: Span { Span(children: []) }
      init(id: ID) {
        self.id = id
        _ = Span(children: [])
      }
      func render() -> String {
        Div(children: []).render()
      }
    }
    """
  #expect(
    sizes(source) == [
      "Page.swift:1: banner: 2", "Page.swift:5: body: 2", "Page.swift:4: rule: 1",
      "Page.swift:8: title: 1", "Page.swift:9: init: 1", "Page.swift:13: render: 1",
    ])
}

/// A stored property's initializer is its body up to the next declaration of its own scope: a member named like a
/// declaration keyword and a closure inside it, the declarations it holds too, leave it open.
@Test func anInitializerRunsToTheNextDeclarationOfItsScope() {
  let source = """
    let rows = [
      Hr(),
      Kind.init(),
      items.map { item in
        let copy = item
        return Br()
      },
      Hr(),
    ]
    """
  #expect(sizes(source) == ["Page.swift:1: rows: 2", "Page.swift:4: a closure in rows: 1"])
}

@Test func aPartIsCountedWhereItIsCalled() {
  let source = """
    struct Card: FlowPart {
      let content: [any Flow]
      init(title: String) {
        content = [Article(children: [H2(children: [Text(title)])])]
      }
    }
    extension Badge: PhrasingPart {}
    func page() -> Main {
      Main(children: [Card(title: "a"), Card(title: "b"), P(children: [Badge()])])
    }
    """
  #expect(sizes(source) == ["Page.swift:8: page: 5", "Page.swift:3: init: 2"])
  let noParts = source.replacingOccurrences(of: ": FlowPart", with: "")
    .replacingOccurrences(of: ": PhrasingPart", with: "")
  #expect(sizes(noParts) == ["Page.swift:3: init: 2", "Page.swift:8: page: 2"])
}

/// Only the type's own inheritance clause makes a part: not a generic parameter's constraint, a `where` clause, a
/// protocol refining one, or a word in the body.
@Test(arguments: [
  ("struct List<Item: FlowPart>: Flow {}", [String]()),
  ("extension Box where T: FlowPart {}", []),
  ("protocol Tile: FlowPart {}", []),
  ("final class Kit {\n  class func make() -> some FlowPart { Card() }\n}", []),
  ("struct Card: Sendable, TypedHTML.FlowPart {}", ["1: Card"]),
  ("extension Kit.Badge: PhrasingPart where T: Sendable {}", ["1: Badge"]),
  ("enum Note<T>: PhrasingPart {}\nactor A {}", ["1: Note"]),
])
func aPartIsATypeWhoseInheritanceClauseNamesOne(source: String, want: [String]) {
  #expect(partDeclarations(in: lex(source)).map { "\($0.line): \($0.name)" } == want)
}

@Test func onlyAnInitCallCounts() {
  let source = """
    func f(kit: Kit) -> Div {
      let a = TypedHTML.Div(children: [])
      let b = kit.Div(children: [])
      let c: [Div] = [], d = Div.self
      // Div(children: [])
      let e = "Div(children: [])"
      return Div(children: [a])
    }
    """
  #expect(sizes(source) == ["Page.swift:1: f: 2"])
  #expect(
    sizes("extension Kit {\n  func Div(children: [Int]) -> Hr { Hr() }\n}") == [
      "Page.swift:2: Div: 1"
    ])
}

@Test func aBodyOverTheLimitIsRefusedNamingItsFix() {
  let calls = Array(repeating: "Br()", count: 101).joined(separator: ", ")
  let source =
    "func short() -> P { P(children: []) }\nfunc page() -> P {\n  P(children: [\(calls)])\n}\n"
  #expect(
    refusals(source) == [
      "Page.swift:2: error: page builds 102 elements in one body (limit 100): split it into parts, each its own function"
    ])
  let atLimit = Array(repeating: "Br()", count: 99).joined(separator: ", ")
  #expect(refusals("func page() -> P {\n  P(children: [\(atLimit)])\n}\n") == [])
}

private func brs(_ count: Int) -> String {
  Array(repeating: "Br()", count: count).joined(separator: ", ")
}

@Test func readmesSizeLineIsWhatTheToolWrites() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().path
  let readme = try String(contentsOfFile: root + "/README.md", encoding: .utf8)
  let source =
    String(repeating: "\n", count: 11) + """
      func jobsPage() -> Main {
        Main(children: [
          Header(children: [\(brs(20))]),
          Section(class: ["job-list"], children: [\(brs(87))]),
          Footer(children: [\(brs(30))]),
        ])
      }
      """
  let lines = lint(
    [(path: "/work/site/Sources/Site/Jobs.swift", text: source)], partSources: [],
    printsCounts: false, target: nil
  ).findings
  #expect(
    lines == [
      "/work/site/Sources/Site/Jobs.swift:12: error: jobsPage builds 141 elements in one body (limit 100): move the Section at line 15 (88 elements, class \"job-list\") into a part, e.g. JobList"
    ])
  #expect(readme.contains("```\n" + lines.joined(separator: "\n") + "\n```"))
}

/// README.md and decision 40 write the limits as a reader takes them in, the small ones as words.
@Test(arguments: [
  (
    document: "README.md",
    wants: [
      "a body that builds more than \(bodyElementLimit) elements",
      "\(inWords(repeatedShapeMinimum.siblings)) or more siblings of one shape too, each of \(inWords(repeatedShapeMinimum.elements)) or more elements",
    ]
  ),
  (
    document: "DESIGN.md",
    wants: [
      "**One body builds at most \(bodyElementLimit) elements**",
      "\(inWords(repeatedShapeMinimum.siblings)) or more calls side by side in one list whose trees of element names match, each of \(inWords(repeatedShapeMinimum.elements)) elements or more",
    ]
  ),
])
func theLimitsADocumentGivesAreThoseABodyIsRefusedAt(document: String, wants: [String]) throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().path
  // Joined by one space, as a document's sentence breaks wherever its line is full.
  let text = try String(contentsOfFile: root + "/" + document, encoding: .utf8)
    .split(whereSeparator: \.isWhitespace).joined(separator: " ")
  for want in wants {
    #expect(
      text.contains(want),
      "\(document) has no \"\(want)\": write there what bodyElementLimit and repeatedShapeMinimum are in Sources/SourceRules/BodySize.swift, or this test as the sentence is now"
    )
  }
}

private func inWords(_ number: Int) -> String {
  let words = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
  return words.indices.contains(number) ? words[number] : "\(number)"
}

@Test func theCutIsTheSubtreeNearestTheTopThatBringsTheBodyWithinTheLimit() {
  let source = """
    func page() -> Main {
      Main(children: [
        Section(id: "jobs", children: [
          Ul(children: [\(brs(60))]),
        ]),
        Section(id: "saved-jobs", children: [Ul(class: ["job-list"], children: [\(brs(43))])]),
      ])
    }
    """
  // 108 elements: the second Section (45) leaves 64; the first (62) is as near the top but larger; the Ul (61) is
  // deeper. A class inside names a kind, where the Section's own id names one.
  #expect(
    refusals(source) == [
      "Page.swift:1: error: page builds 108 elements in one body (limit 100): move the Section at line 6 (45 elements, class \"job-list\") into a part, e.g. JobList"
    ])
}

@Test func whenNoCutIsEnoughTheLargestIsNamed() {
  let source = """
    func page() -> Table {
      Table(
        caption: Caption(children: [\(brs(30))]),
        children: [
          Div(children: [\(brs(4))]),
          Div(children: [\(brs(9))]),
        ],
        other: [\(brs(70))])
    }
    """
  // 117 elements: the second Div (10) leaves 108; the Caption (31) would leave 87, but a typed field takes no part.
  #expect(
    refusals(source) == [
      "Page.swift:1: error: page builds 117 elements in one body (limit 100): move the Div at line 6 (10 elements) into a part"
    ])
}

@Test func aCutIsAChildrenElementNotATypedField() {
  let source = """
    func list() -> Ul {
      Ul(items: [
        Li(children: [Div(id: "open-jobs", children: [\(brs(60))])]),
        Li(children: [\(brs(45))]),
      ])
    }
    """
  // 109 elements: each Li is nearer the top, but items: takes an Li, not a part. With no class, the id names it.
  #expect(
    refusals(source) == [
      "Page.swift:1: error: list builds 109 elements in one body (limit 100): move the Div at line 3 (61 elements, id \"open-jobs\") into a part, e.g. OpenJobs"
    ])
  // A children: list of a call that builds no element is not the Main's.
  let wrapped = """
    func page() -> Main {
      Main(children: [wrap(children: [Section(children: [\(brs(60))])]), \(brs(45))])
    }
    """
  #expect(
    refusals(wrapped) == [
      "Page.swift:1: error: page builds 107 elements in one body (limit 100): split it into parts, each its own function"
    ])
}

@Test func aSuggestedNameIsNoElementsName() {
  let source = """
    func page() -> Body {
      Body(children: [Div(class: ["header"], children: [\(brs(60))]), \(brs(45))])
    }
    """
  #expect(
    refusals(source) == [
      "Page.swift:1: error: page builds 107 elements in one body (limit 100): move the Div at line 2 (61 elements, class \"header\") into a part, e.g. HeaderPart"
    ])
}

/// A cut is described by a class or id literal its own call holds, written plainly: not an empty one, one with an
/// escape, a regex or one of an element after it.
@Test func aCutIsDescribedOnlyByAPlainLiteralItHolds() {
  let source = """
    func page() -> Main {
      Main(children: [
        Div(class: [""], id: "jobs-\\(x)", hidden: rows.matches(id: /row/), children: [\(brs(60))]),
        P(class: ["note"]),
        \(brs(45)),
      ])
    }
    """
  #expect(
    refusals(source) == [
      "Page.swift:1: error: page builds 108 elements in one body (limit 100): move the Div at line 3 (61 elements) into a part"
    ])
}

/// A backslash with a combining mark after it is a backslash: a literal that holds one is no plain literal.
@Test(arguments: ["", "\u{301}"])
func aLiteralWithABackslashNamesNoPart(mark: String) {
  let source = """
    func page() -> Body {
      Body(children: [Div(class: [#"job\\\(mark)list"#], children: [\(brs(60))]), \(brs(45))])
    }
    """
  #expect(
    refusals(source) == [
      "Page.swift:1: error: page builds 107 elements in one body (limit 100): move the Div at line 2 (61 elements) into a part"
    ])
}

@Test func aLiteralNotStartingWithALetterSuggestsNoName() {
  let source = """
    func page() -> Body {
      Body(children: [Div(class: ["2-col"], children: [\(brs(60))]), \(brs(45))])
    }
    """
  #expect(
    refusals(source) == [
      "Page.swift:1: error: page builds 107 elements in one body (limit 100): move the Div at line 2 (61 elements, class \"2-col\") into a part"
    ])
}

/// A part's call stays in the body, so a cut of n elements takes n - 1 away: of 105, the Div's 5 leave 101, and the
/// Section's 6 leave 100.
@Test func aCutLeavesThePartsCallInTheBody() {
  let source = """
    func page() -> Main {
      Main(children: [Div(children: [\(brs(4))]), Section(children: [\(brs(5))]), \(brs(93))])
    }
    """
  #expect(
    refusals(source) == [
      "Page.swift:1: error: page builds 105 elements in one body (limit 100): move the Section at line 2 (6 elements) into a part"
    ])
}

@Test func aSubtreeOverTheLimitIsNoCut() {
  let source = """
    func page() -> Main {
      Main(children: [Div(children: [\(brs(100))]), \(brs(10))])
    }
    """
  #expect(
    refusals(source) == [
      "Page.swift:1: error: page builds 112 elements in one body (limit 100): split it into parts, each its own function"
    ])
}

@Test func siblingsOfOneShapeAreNamed() {
  let source = """
    func nav() -> Ul {
      Ul(children: [
        Li(children: [A(href: "/a", children: ["A"])]),
        Li(children: [A(href: "/b", children: ["B"])]),
        Li(children: [A(href: "/c", children: ["C"])]),
        Li(children: [Strong(children: ["D"])]),
      ])
    }
    """
  let item = (path: "Item.swift", text: "struct Item: PhrasingPart {}\n")
  #expect(
    refusals(source, others: [item]) == [
      "Page.swift:3: error: 3 siblings at lines 3–5 have one shape (Li(A)): write one part and map an array of their values (see Item.swift:1)"
    ])
}

@Test(arguments: [
  // Two of one shape.
  "Ul(children: [Li(children: [A(href: \"/a\")]), Li(children: [A(href: \"/b\")])])",
  // Single elements differ in their text alone.
  "Tr(cells: [Td(children: [\"a\"]), Td(children: [\"b\"]), Td(children: [\"c\"])])",
  // Not side by side: another shape between them.
  "Div(children: [P(children: [Em()]), P(children: [Em()]), Hr(), P(children: [Em()])])",
  // Each in a list of its own.
  "Div(children: [P(children: [Em()])]); _ = Div(children: [P(children: [Em()])]); _ = Div(children: [P(children: [Em()])])",
  // Mapped already: one call in a closure.
  "Ul(children: items.map { Li(children: [A(href: $0)]) })",
  // A call in a closure is no child of the call around it.
  "Ul(children: [Li(children: a.map { A(href: $0) }), Li(children: b.map { A(href: $0) }), Li(children: c.map { A(href: $0) })])",
])
func aRepeatedShapeNeedsThreeSiblingsOfTwoElementsSideBySide(body: String) {
  let source = "func f() {\n  _ = \(body)\n}\n"
  #expect(refusals(source) == [])
}

@Test func repeatedShapesAreNamedInWrittenOrder() {
  let em = "P(children: [Em()])"
  let li = "Li(children: [A()])"
  let source =
    "func f() {\n  _ = Div(children: [\(em), Div(children: [\(li), \(li), \(li)]), \(em), \(em), \(em)])\n}\n"
  let fix = "write one part and map an array of their values"
  #expect(
    refusals(source) == [
      "Page.swift:2: error: 3 siblings at line 2 have one shape (Li(A)): \(fix)",
      "Page.swift:2: error: 3 siblings at line 2 have one shape (P(Em)): \(fix)",
    ])
}

@Test(arguments: [
  ("let (a, b) = (Div(children: []), Hr())", "(a, b): 2"),
  ("let (\n  a, b) = (Div(children: []), Hr())", "(a, b): 2"),
  ("let (a, (b, c)) = (Div(children: []), (Hr(), Br()))", "(a, (b, c)): 3"),
  ("var (a, b): (Div, Hr) = (Div(children: []), Hr())", "(a, b): 2"),
  ("let (_, b) = (Div(children: []), Hr())", "(_, b): 2"),
  ("let (x: a, y: b) = (x: Div(children: []), y: Hr())", "(x: a, y: b): 2"),
])
func aTuplePatternsInitializerIsOneBodyNamedForThePattern(source: String, body: String) {
  #expect(sizes(source) == ["Page.swift:1: \(body)"])
}

private func nestedDivs(_ depth: Int) -> String {
  "let page = " + String(repeating: "Div(children: [", count: depth) + "Hr()"
    + String(repeating: "])", count: depth) + "\n"
}

/// `lint` has the source from a file, which may nest elements as deep as it likes: a walk that called itself for each
/// ended the process. The siblings that are alike are refused with their shape, whose text nests as deep.
@Test func elementsNestedWithoutEndAreReadOnASmallStack() {
  let depth = 10_000
  #expect(onASmallStack { refusals(nestedDivs(depth)) }.count == 1)
  let row =
    String(repeating: "Div(children: [", count: depth) + String(repeating: "])", count: depth)
  let alike = onASmallStack { refusals("let page = Div(children: [\(row), \(row), \(row)])\n") }
  let shape =
    String(repeating: "Div(", count: depth - 1) + "Div" + String(repeating: ")", count: depth - 1)
  #expect(
    alike.last
      == "Page.swift:1: error: 3 siblings at line 1 have one shape (\(shape)): write one part and map an array of their values"
  )
}

@Test func elementsNestedInOneAnotherAreReadInATimeThatGrowsAsTheyDo() {
  let growth = Growth(from: 200, of: nestedDivs, walk: { #expect(refusals($0).count <= 1) })
  #expect(growth.isLinear, "\(growth)")
}

/// Alike in their names and in how they hold each other: a name moved out of another is another shape.
@Test func siblingsOfTheSameNamesHeldOtherwiseAreOfOtherShapes() {
  let rows =
    "Li(children: [Span(children: [Em(children: [])])]), Li(children: [Span(children: []), Em(children: [])])"
  #expect(refusals("let list = Ul(items: [\(rows), \(rows), \(rows)])\n") == [])
}
