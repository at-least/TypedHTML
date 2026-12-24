import Foundation
import SourceRules
import Testing

// Decision 35.

/// TypedHTML imports the rules it shares with the lint, `AttributeRules`, which imports nothing (decision 13).
@Test(
  arguments: [("TypedHTML", ["AttributeRules"]), ("AttributeRules", [])] as [(String, Set<String>)])
func theLibraryBreaksNoSourceRule(target: String, allowedImports: Set<String>) throws {
  let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("Sources/\(target)")
  let files = try FileManager.default.contentsOfDirectory(atPath: sources.path).filter {
    $0.hasSuffix(".swift")
  }
  #expect(files.count >= 2)
  var findings: [String] = []
  for file in files.sorted() {
    let source = try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8)
    let tokens = lex(source)
    findings += sourceFindings(tokens, allowedImports: allowedImports).map {
      "Sources/\(target)/\(file):\($0)"
    }
    // A consumer of TypedHTML never imports the module or sees its names.
    for (index, token) in tokens.enumerated() where token.code == "import" {
      #expect(
        tokens[..<index].last?.code == "internal",
        "\(file):\(token.line): write internal import AttributeRules")
    }
  }
  #expect(findings == [])
}

/// What a consumer applies the rules with, and the init reader a kit's generator reads its parts with (decision 63);
/// the rest is `package`, `typedhtml-lint`'s and this package's tests'. A name whose `@available(…, unavailable, …)`
/// stands right before its `public` is none a consumer can use, and is held apart.
@Test func thePublicSurfaceIsTheLexerTheRulesAndTheInitReader() throws {
  let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources/SourceRules")
  var declared: Set<String> = []
  var unavailable: Set<String> = []
  for file in try FileManager.default.contentsOfDirectory(atPath: sources.path)
  where file.hasSuffix(".swift") {
    let tokens = lex(try String(contentsOf: sources.appending(path: file), encoding: .utf8))
    for (index, token) in tokens.enumerated() where token.code == "public" {
      guard
        let keyword = tokens[(index + 1)...].firstIndex(where: {
          ["struct", "enum", "func", "let", "var", "init", "class", "protocol", "typealias"]
            .contains($0.code)
        }), let name = tokens[tokens[keyword].code == "init" ? keyword : keyword + 1].code
      else { continue }
      if Modifiers(before: index, in: tokens).isUnavailable {
        unavailable.insert(name)
      } else {
        declared.insert(name)
      }
    }
  }
  #expect(
    declared == [
      "Token", "Kind", "kind", "code", "literal", "written", "line", "==", "literalSegments",
      "lex",
      "SourceFinding", "problem", "fix", "init", "description", "sourceFindings",
      "SwiftInit", "typePath", "declaration", "isUnavailable", "parameters", "SwiftParameter",
      "label", "type", "defaultValue", "UnreadInit", "reason", "SwiftInits", "inits", "unread",
      "typePaths", "swiftInits",
    ])
  #expect(unavailable == ["text"])
}

/// Decision 53: a kit refuses a value its part writes into no element by `KitRefusal(refusing:)`, so each type an
/// element's init takes and refuses has one, or is named here with why it has none.
@Test func everyElementValueTypeWithRefusalsHasAKitRefusalInit() throws {
  let withoutOne: Set<String> = [
    // Decision 39: an operation for kits comes with its need, and no kit's part takes one of SVG's values or a
    // MediaResource, whose URL it can refuse itself.
    "MediaResource", "Paint", "SVGLength", "ViewBox",
  ]
  let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources/TypedHTML")
  func source(_ file: String) throws -> String {
    try String(contentsOf: sources.appending(path: file), encoding: .utf8)
  }
  func parameterTypes(_ file: String, where isWanted: (SwiftParameter) -> Bool) throws
    -> Set<String>
  {
    let parameters = swiftInits(in: try source(file)).inits.filter { !$0.isUnavailable }
      .flatMap(\.parameters)
    return Set(parameters.filter(isWanted).map { $0.type.filter { !"[]?".contains($0) } })
  }
  let elementFiles = ["Elements.generated.swift", "SVG.generated.swift"]
  let taken = try elementFiles.reduce(into: Set<String>()) {
    $0.formUnion(try parameterTypes($1) { _ in true })
  }
  var refusing: Set<String> = []
  for file in try FileManager.default.contentsOfDirectory(atPath: sources.path)
  where file.hasSuffix(".swift") && !elementFiles.contains(file) {
    refusing.formUnion(typesWithRefusals(in: lex(try source(file))))
  }
  let have = try parameterTypes("Part.swift") { $0.label == "refusing" }
  #expect(
    taken.intersection(refusing).subtracting(withoutOne) == have,
    "give Part.swift's KitRefusal an init(refusing:) for the type, or name it in withoutOne with why"
  )
  #expect(withoutOne.subtracting(taken.intersection(refusing)) == [], "no longer one: delete it")
}

/// Each type declared at the file's top with a `check(…into:)` of its own or a stored `refused`.
private func typesWithRefusals(in tokens: [Token]) -> Set<String> {
  var found: Set<String> = []
  var depth = 0
  var type = ""
  for (index, token) in tokens.enumerated().dropLast(2) {
    let next = tokens[index + 1].code
    switch token.code {
    case "{": depth += 1
    case "}": depth -= 1
    case "struct", "enum", "extension": if depth == 0, let next { type = next }
    case "func" where next == "check":
      if tokens[index...].prefix(while: { $0.code != "{" }).contains(where: { $0.code == "into" }) {
        found.insert(type)
      }
    case "let" where next == "refused": found.insert(type)
    default: break
    }
  }
  return found
}

private func problems(_ source: String) -> [String] {
  sourceFindings(lex(source)).map { "\($0.line): \($0.problem)" }
}

/// A stored `var` in a type, however it is declared and wherever its declaration ends (a new line, an `=`, an
/// observer, the end of the source).
@Test(arguments: [
  ("struct A {\n  var x: Int\n}", "2: stored var x in A"),
  ("struct A {\n  var x = 0\n}", "2: stored var x in A"),
  ("struct A {\n  private(set) var x: Int\n}", "2: stored var x in A"),
  ("final class A {\n  var x: [Int] = []\n}", "2: stored var x in A"),
  ("struct A {\n  lazy var x = 0\n}", "2: stored var x in A"),
  ("struct A {\n  let brace = /}/\n  var x = 0\n}", "3: stored var x in A"),
  ("struct A {\n  var x: Int {\n    didSet {}\n  }\n}", "2: stored var x in A"),
  ("struct A {\n  struct B {\n    var y: Int\n  }\n}", "3: stored var y in B"),
  ("struct A: Copyable {\n  var x = 0\n}", "2: stored var x in A"),
  ("struct A {\n  var x: Int\n  func f() {}\n}", "2: stored var x in A"),
  ("struct A {\n  var x = { 1 }()\n}", "2: stored var x in A"),
  ("struct A {\n  var x: Int", "2: stored var x in A"),
])
func aStoredVarInATypeIsRefused(source: String, want: String) {
  #expect(problems(source) == [want])
}

@Test func aCopyableStructWithANoncopyableTypeParameterRefusesAStoredVar() {
  let source = """
    struct Box<T: ~Copyable> {
      var count = 0
    }
    """
  #expect(problems(source) == ["2: stored var count in Box"])
}

/// A computed `var`, a local one, a protocol's requirement and a noncopyable struct's instance `var` pass.
@Test(arguments: [
  "struct A {\n  var x: Int { 1 }\n}",
  "struct A {\n  var x: Int {\n    get { 1 }\n    set {}\n  }\n}",
  "struct A {\n  var f: (Int) -> Int { { $0 } }\n}",
  "struct A {\n  func f() {\n    var y = 0\n    y += 1\n  }\n}",
  "struct A {\n  let x = {\n    var y = 0\n    return y\n  }()\n}",
  "final class A {\n  class func f() {\n    var y = 0\n    y += 1\n  }\n}",
  "protocol P {\n  var x: Int { get }\n}",
  "enum A {\n  static var x: Int { 1 }\n}",
  "struct A: ~Copyable {\n  var bytes: [UInt8] = []\n}",
  "struct A: Sendable, ~Copyable {\n  private var bytes: [UInt8] = []\n}",
])
func aVarNoOneElseSeesChangePasses(source: String) {
  #expect(problems(source) == [])
}

@Test(arguments: [
  ("enum A {\n  static var x = 0\n}", "2: static var x in A, state every caller shares"),
  (
    "extension A {\n  static var cache: [Int] = []\n}",
    "2: static var cache in A, state every caller shares"
  ),
  (
    "struct A: ~Copyable {\n  static var x = 0\n}",
    "2: static var x in A, state every caller shares"
  ),
  ("final class A {\n  class var x = 0\n}", "2: static var x in A, state every caller shares"),
])
func aStoredStaticVarIsRefusedAsSharedState(source: String, want: String) {
  #expect(problems(source) == [want])
}

@Test func aVarAtFileScopeIsRefused() {
  #expect(problems("var counter = 0") == ["1: var counter at file scope, a global that changes"])
}

/// A computed property's type may stand on the lines after its colon, and one with no body is stored on them too.
@Test func aVarWhoseTypeIsWrappedIsReadToItsBody() {
  let source = """
    struct A {
      var rows:
        [Int]
      {
        []
      }
      var table: Dictionary<
        String, Int
      > { [:] }
      var stored:
        [Int]
      let other: Int
    }
    """
  #expect(problems(source) == ["10: stored var stored in A"])
}

@Test(arguments: [
  ("final class A: @unchecked Sendable {}", "1: @unchecked Sendable"),
  ("nonisolated(unsafe) let shared = 0", "1: nonisolated(unsafe)"),
])
func anExemptionFromTheConcurrencyCheckIsRefused(source: String, want: String) {
  #expect(problems(source) == [want])
}

@Test func nonisolatedWithoutUnsafeIsNoExemption() {
  #expect(problems("nonisolated(nonsending) func f() async {}") == [])
}

@Test(arguments: [
  ("public final class A {}", "1: public class A"),
  ("public class A {}", "1: public class A"),
  ("open class A {}", "1: public class A"),
  ("@_spi(Raw) public actor A {}", "1: public actor A"),
  ("public distributed actor A {}", "1: public actor A"),
  ("public @available(macOS 26, *) final class A {}", "1: public class A"),
  ("public @Kit.Traced final class A {}", "1: public class A"),
  ("public @Kit.Traced<Int>(by: 2) final class A {}", "1: public class A"),
])
func aPublicClassOrActorIsRefused(source: String, want: String) {
  #expect(problems(source) == [want])
}

@Test func aPublicStructOrEnumAndAnInternalClassPass() {
  #expect(
    problems(
      "public struct A {}\npublic enum B {}\nfinal class Storage: Sendable {\n  let x: Int\n}")
      == [])
}

/// An enum's case whose name is a modifier's word is no modifier of the declaration after it.
@Test(arguments: [
  "enum Door {\n  case open(Int)\n  final class Box {}\n}",
  "enum Door {\n  case shut, open(Int)\n  final class Box {}\n}",
  "enum Door {\n  case open\n  final class Box {}\n}",
  "enum Door {\n  case shut, open\n  actor Box {}\n}",
  "enum Ring<let count: Int> {\n  case shut, open\n  final class Box {}\n}",
  "enum Ring<let count: Int> {\n  case shut, open(Int)\n}",
  "enum Door: Int {\n  case shut = -1, open\n  final class Box {}\n}",
  "enum Door: Double {\n  case shut = -1.5e-3, ajar = 2, open\n  final class Box {}\n}",
  "enum Door: String {\n  case shut = \"s\", open\n  final class Box {}\n}",
  "enum Door: Int {\n  case shut=1, open\n  final class Box {}\n}",
  "indirect enum Door<Key>: Equatable where Key: Equatable {\n  case shut(Key, [Int]), open\n  final class Box {}\n}",
])
func aCaseSpelledAsAModifierIsNone(source: String) {
  #expect(problems(source) == [])
}

/// Swift takes `actor` for a name too, a case's or a variable's, which opens no type: a `var` after it is stored in none.
@Test(arguments: [
  "enum Role {\n  case director, actor\n  var title: String { var out = \"\"; out += name; return out }\n}",
  "let lead = actor\nlet counts = rows.map { row in var n = 0; n += row; return n }",
  "let lead = actor\nrender {\n  var x = lead\n  x += 1\n}",
  "let lead = \"\"\"\n  \\(actor)\n  \"\"\"\nrender {\n  var x = lead\n  x += name\n}",
])
func aNameSpelledActorOpensNoType(source: String) {
  #expect(problems(source) == [])
}

/// The `case` of a pattern declares no name: what stands after it, or after a comma behind it, is a use.
@Test(arguments: [
  ("if case nil = other, getenv(\"X\") != nil { return true }", "getenv reaches the environment"),
  ("if case kind = other, open(path, 0) > 0 { return true }", "open reaches the file system"),
  ("switch n { case limit, random(): return true\n default: break }", "random reaches randomness"),
  (
    "guard case kind = other, open(path, 0) > 0 else { return true }",
    "open reaches the file system"
  ),
  ("while case kind = other, open(path, 0) > 0 {}", "open reaches the file system"),
  ("for case random() in all {}", "random reaches randomness"),
])
func aCallAfterACasePatternIsRefused(statement: String, problem: String) {
  #expect(problems("func f() -> Bool {\n  \(statement)\n  return false\n}") == ["2: \(problem)"])
  #expect(
    problems("enum E {\n  case a\n  func f() -> Bool {\n    \(statement)\n    return false\n  }\n}")
      == ["4: \(problem)"])
}

@Test func aPropertysPatternInAnEnumsBodyDeclaresNoCase() {
  let source = """
    enum Door {
      case shut
      static let isOpen = if case nil = other, open(path, 0) > 0 { true } else { false }
    }
    """
  #expect(problems(source) == ["3: open reaches the file system"])
}

/// Nor does the list of an attribute after the case: what stands in it is a use.
@Test(arguments: ["case shut", "case shut(Int)", "case ajar, shut = -1.5"])
func aNameInAnAttributeAfterACaseIsNoCase(cases: String) {
  #expect(
    problems("enum Door {\n  \(cases)\n  @Cached<Int, Date> static func f() {}\n}")
      == ["3: Date reaches a clock"])
}

/// Nor is a function called on the line before: this one is the C library's, and Box is not public.
@Test func aCallSpelledAsAModifierIsNone() {
  #expect(
    problems("func enter() {\n  open(door)\n  final class Box {}\n}")
      == ["2: open reaches the file system"])
}

/// What a modifier takes in parentheses hides none before it, and a noncopyable struct's own `var` passes still.
@Test func aStaticVarIsRefusedPastAModifiersParentheses() {
  let source = """
    struct Buffer: ~Copyable {
      static unowned(safe) var shared: AnyObject = box
      unowned(safe) var owner: AnyObject = box
    }
    """
  #expect(problems(source) == ["2: static var shared in Buffer, state every caller shares"])
}

@Test(arguments: [
  ("import Foundation", "1: import Foundation"),
  ("@_spi(Raw) import Foundation", "1: import Foundation"),
])
func anImportIsRefused(source: String, want: String) {
  #expect(problems(source) == [want])
}

@Test func aMemberNamedImportIsNoImport() {
  #expect(problems("let y = module.import") == [])
}

@Test func anAllowedImportPasses() {
  #expect(
    sourceFindings(
      lex("import TypedHTML\n@_spi(Raw) import TypedHTML"), allowedImports: ["TypedHTML"]) == [])
}

@Test func theImportRefusalNamesTheAllowedModules() {
  let got = sourceFindings(lex("import Foundation"), allowedImports: ["TypedHTML", "CiderKit"])
  #expect(
    got.map(\.description) == [
      "1: import Foundation: the library uses the standard library, CiderKit, TypedHTML alone, so a render reads nothing but the node (TypedHTML's decision 13)"
    ])
}

@Test(arguments: [
  ("let x = Int.random(in: 0..<2)", "1: random reaches randomness"),
  ("let fd = open(\"/x\", 0)", "1: open reaches the file system"),
  ("let s = \"at \\(Date())\"", "1: Date reaches a clock"),
])
func anImpureNameUsedIsRefused(source: String, want: String) {
  #expect(problems(source) == [want])
}

/// A declaration of an impure name is not a use of it (Lucide has an icon named shuffle), nor is `open` not called.
@Test(arguments: [
  "let randomness = 0",
  "let random = 3",
  "extension Icons {\n  public static func shuffle() -> SVG { svg }\n}",
  "struct B {\n  let `class`: [Int]\n  func f() { walker.visit(open) }\n  init(open: Int) { self.class = [open] }\n}",
])
func anImpureNameNotUsedPasses(source: String) {
  #expect(problems(source) == [])
}

@Test(arguments: [
  ("func f(a: Int? = .none, b: Int) {}", "1: a parameter defaulted to .none"),
  ("init(\n  a: Int,\n  b: ARIA? = Optional.none\n) {}", "3: a parameter defaulted to .none"),
  ("func f(a: Int? = Int?.none) {}", "1: a parameter defaulted to .none"),
])
func aParameterDefaultedToNoneIsRefused(source: String, want: String) {
  #expect(problems(source) == [want])
}

@Test func noneOutsideADefaultPasses() {
  #expect(
    problems(
      "func f(a: Int? = nil) {\n  let b: Int? = .none\n  g(x: .none, y: b)\n  if case .none = a {}\n  let c = Mode.none, d = 1\n  run({ let e = Mode.none, f = 1 })\n}"
    )
      == [])
}

/// What a literal or a comment holds is no code.
@Test(arguments: [
  "let s = \"var x = Date() // open(\"",
  "let s = #\"\"var\" \\(Date())\"#",
  "let s = \"\"\"\n  var x = 0\n  \"\"\"",
  "// var x = Date()\nlet y = 0",
  "/* var /* nested */ Date() */\nlet y = 0",
])
func aLiteralOrACommentIsNotRead(source: String) {
  #expect(problems(source) == [])
}

/// An acceptance test goes in through what a site calls and reads the result back the same way: it sees no
/// internal name, so a redesign inside the library leaves it standing.
@Test func theAcceptanceTestsImportOnlyWhatASiteImports() throws {
  let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().appending(path: "AcceptanceTests")
  var refused: [String] = []
  for file in try FileManager.default.contentsOfDirectory(atPath: tests.path).sorted()
  where file.hasSuffix(".swift") {
    let source = try String(contentsOf: tests.appending(path: file), encoding: .utf8)
    refused += importsNoSiteWrites(source).map { "Tests/AcceptanceTests/\(file):\($0)" }
  }
  #expect(
    refused == [],
    "an acceptance test imports what a site imports: TypedHTML (or its Raw SPI), Testing, Foundation, Synchronization; move a test of an internal to a unit test target"
  )
}

/// A keyword before a parameter's own name is its label: an init's body is no type's, and `import` there imports nothing.
@Test func aKeywordLabellingAParameterIsNoDeclaration() {
  let source = """
    public struct Badge {
      public init(class classes: [Class] = [], import name: String) {
        var count = 0
        count += 1
      }
    }
    """
  #expect(sourceFindings(lex(source)) == [])
}

/// Each import a site does not write, by the line it stands on, whatever its layout.
@Test(arguments: [
  (
    "import TypedHTML\n@_spi(Raw) import TypedHTML\nimport Testing\n// @testable import TypedHTML",
    []
  ),
  ("#if os(Linux)\n  @testable import TypedHTML\n#endif", ["2: @testable"]),
  ("@testable\nimport TypedHTML", ["1: @testable"]),
  ("import\tSourceRules", ["1: import SourceRules"]),
  ("@_spi(Other) import TypedHTML", ["1: @_spi(Other)"]),
])
func anImportNoSiteWritesIsFound(source: String, want: [String]) {
  #expect(importsNoSiteWrites(source) == want)
}

private func importsNoSiteWrites(_ source: String) -> [String] {
  let modules: Set<String> = ["TypedHTML", "Testing", "Foundation", "Synchronization"]
  let tokens = lex(source)
  return tokens.enumerated().compactMap { index, token in
    let next = tokens.dropFirst(index + 1).prefix(3)
    let imported = next.first?.written ?? ""
    switch token.code {
    case "@testable": return "\(token.line): @testable"
    case "@_spi" where next.map(\.code) != ["(", "Raw", ")"]:
      return "\(token.line): @_spi\(next.map(\.written).joined())"
    case "import" where !modules.contains(imported):
      return "\(token.line): import \(imported)"
    default: return nil
    }
  }
}

/// spec/README.md: a page a comment cites by its file's name is pinned, so a reader finds there what the code follows.
@Test func eachPageACommentCitesIsPinnedInSpec() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  let pinned = Set(
    try FileManager.default.subpathsOfDirectory(atPath: root.appending(path: "spec").path)
      .compactMap { $0.split(separator: "/").last.map(String.init) })
  var places: [String: [(file: String, line: Int)]] = [:]
  for folder in ["Sources", "Tests"] {
    let paths = try FileManager.default.subpathsOfDirectory(
      atPath: root.appending(path: folder).path)
    for path in paths.sorted() where path.hasSuffix(".swift") {
      let source = try String(
        contentsOf: root.appending(path: folder).appending(path: path), encoding: .utf8)
      for citation in pagesCited(in: source) {
        places[citation.page, default: []].append(("\(folder)/\(path)", citation.line))
      }
    }
  }
  let citing = Set(places.values.joined().map(\.file))
  for file in [
    "Sources/TypedHTML/PageRules.swift", "Tests/GenerateTests/GeneratedFileTests.swift",
  ] {
    #expect(
      citing.contains(file),
      """
      this test read no citation in \(file), which it names as a file whose comments cite a page: where the file is \
      there and cites one, mend the folders or the filter of this test's walk, which passed it over; where it moved, \
      write its new path here; where its comments cite no page any more, name here another file of its folder, Sources \
      or Tests, whose comments do
      """)
  }
  for (page, citations) in places.sorted(by: { $0.key < $1.key }) where !pinned.contains(page) {
    let name = page.dropLast(".html".count)
    Issue.record(
      """
      \(citations.map { "\($0.file):\($0.line)" }.joined(separator: ", ")): a comment cites \(page), and spec/ holds \
      no file of that name, where each page a comment cites by its file's name is pinned. The name does not tell which \
      site the page is of (the HTML standard, a W3C page, htmx's): read the comment and its neighbours for it. Download \
      the page into spec/ as \(page), write spec/\(name).date as spec/README.md describes one, and add to the list in \
      spec/README.md the line "- `\(page)`: <what the code follows it for>". A page of htmx's goes into spec/htmx/, with \
      its download told in spec/htmx.date, and the list has the folder's line already. Where the comment means no page \
      but the html of a Swift value, write "the html of \(name)" there, which cites nothing
      """)
  }
}

@Test(arguments: [
  ("let a = 0\n\n\n/// films.html, the cast.\nlet b = 0", ["4: films.html"]),
  ("let a = 0  // films.html and cast-1.2.html's", ["1: films.html", "1: cast-1.2.html"]),
  (
    "/* https://example.com/films.html#cast\n   and cast.html */",
    ["1: films.html", "2: cast.html"]
  ),
  ("// Overview.html, my_films.html", ["1: Overview.html", "1: my_films.html"]),
  ("// films.htmlx, inputs.htmlARIA", []),
  ("let a = \"https://example.com/films.html\"  // cast.html", ["1: cast.html"]),
  ("let a = \"\"\"\n  b\n  \"\"\"  // films.html", ["3: films.html"]),
  ("let a = \"\"\"\n  // films.html\n  \"\"\"\nlet b = page.html", []),
])
func aPageIsReadFromACommentByItsLine(source: String, want: [String]) {
  #expect(pagesCited(in: source).map { "\($0.line): \($0.page)" } == want)
}

private func pagesCited(in source: String) -> [(line: Int, page: String)] {
  // The lexer gives a comment no token, so what no token covers is the comments, each still on its line.
  var comments = Array(source.utf8)
  for token in lex(source) {
    for index in token.range where comments[index] != UInt8(ascii: "\n") {
      comments[index] = UInt8(ascii: " ")
    }
  }
  let lines = String(decoding: comments, as: UTF8.self)
    .split(separator: "\n", omittingEmptySubsequences: false)
  return lines.enumerated().flatMap { index, line in
    line.matches(of: /[A-Za-z0-9_][A-Za-z0-9_.\-]*\.html(?![A-Za-z0-9])/).map {
      (line: index + 1, page: String($0.output))
    }
  }
}

/// The compiler's words README.md quotes are those the fixtures hold the compiler to (decision 15).
@Test(arguments: ["div-in-p", "li-in-div"])
func readmesCompileErrorsAreTheFixtures(fixture: String) throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  let readme = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
    .split(whereSeparator: \.isWhitespace).joined(separator: " ")
  let source = try String(
    contentsOf: root.appending(path: "Tests/CompileFail/\(fixture).swift"), encoding: .utf8)
  let first = try #require(source.split(separator: "\n").first)
  let words = first.dropFirst("// error: ".count)
  #expect(readme.contains("\"\(words)\""), "README.md quotes no \"\(words)\"")
}

/// README.md tells a site which htmx to serve: the one whose pages spec/htmx holds (decision 27).
@Test func readmeNamesTheHtmxThatSpecPins() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  let pin = try String(contentsOf: root.appending(path: "spec/htmx.date"), encoding: .utf8)
  let version = try #require(
    pin.firstMatch(of: /npm's latest htmx\.org each day was ([0-9]+\.[0-9]+\.[0-9]+)/)?.output.1,
    "spec/htmx.date: no \"npm's latest htmx.org each day was <version>\": write the version its pages were read for so"
  )
  let readme = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
    .split(whereSeparator: \.isWhitespace).joined(separator: " ")
  let sentence = "`Hx` writes what htmx \(version) reads, which is the version to serve"
  let named = readme.contains(sentence)
  #expect(
    named,
    "README.md names another htmx than spec/htmx.date's \(version): write \"\(sentence)\", and what the versions before it make of it, there and in decision 27"
  )
}
