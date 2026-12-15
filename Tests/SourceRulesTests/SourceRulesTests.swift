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
    findings += sourceFindings(lex(source), allowedImports: allowedImports).map {
      "Sources/\(target)/\(file):\($0)"
    }
    // A consumer of TypedHTML never imports the module or sees its names.
    for line in source.split(separator: "\n") where line.contains("import AttributeRules") {
      #expect(
        line == "internal import AttributeRules", "\(file): write internal import AttributeRules")
    }
  }
  #expect(findings == [])
}

/// What a consumer applies the rules with, and the init reader a kit's generator reads its parts with (decision 63);
/// the rest is `package`, `typedhtml-lint`'s and this package's tests'.
@Test func thePublicSurfaceIsTheLexerTheRulesAndTheInitReader() throws {
  let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources/SourceRules")
  var declared: Set<String> = []
  for file in try FileManager.default.contentsOfDirectory(atPath: sources.path)
  where file.hasSuffix(".swift") {
    let tokens = lex(try String(contentsOf: sources.appending(path: file), encoding: .utf8))
    for (index, token) in tokens.enumerated() where token.kind == .word && token.text == "public" {
      guard
        let keyword = tokens[(index + 1)...].firstIndex(where: {
          ["struct", "enum", "func", "let", "var", "init", "class", "protocol", "typealias"]
            .contains($0.text)
        })
      else { continue }
      declared.insert(tokens[keyword].text == "init" ? "init" : tokens[keyword + 1].text)
    }
  }
  #expect(
    declared == [
      "Token", "Kind", "kind", "text", "line", "literalSegments", "lex",
      "SourceFinding", "problem", "fix", "init", "description", "sourceFindings",
      "SwiftInit", "typePath", "declaration", "isUnavailable", "parameters", "SwiftParameter",
      "label", "type", "defaultValue", "UnreadInit", "reason", "SwiftInits", "inits", "unread",
      "typePaths", "swiftInits",
    ])
}

@Test func everyElementValueTypeWithRefusalsHasAKitRefusalInit() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  let part = try String(
    contentsOf: root.appending(path: "Sources/TypedHTML/Part.swift"), encoding: .utf8)
  let tokens = lex(part)
  var refusedTypes: Set<String> = []
  for index in tokens.indices.dropLast(5)
  where tokens[index].text == "init" && tokens[index + 1].text == "("
    && tokens[index + 2].text == "refusing" && tokens[index + 4].text == ":"
  {
    refusedTypes.insert(tokens[index + 5].text)
  }
  let want: Set<String> = [
    "Words", "ID", "Class", "FormName", "LanguageTag", "Alt", "Hx", "ARIA", "ButtonCommand",
    "Attribute", "DataAttribute",
  ]
  #expect(refusedTypes == want, "missing or unexpected KitRefusal(refusing:) inits")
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
      "func f(a: Int? = nil) {\n  let b: Int? = .none\n  g(x: .none, y: b)\n  if case .none = a {}\n}"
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
  let allowed: Set<String> = [
    "import TypedHTML", "@_spi(Raw) import TypedHTML", "import Testing", "import Foundation",
    "import Synchronization",
  ]
  var refused: [String] = []
  for file in try FileManager.default.contentsOfDirectory(atPath: tests.path).sorted()
  where file.hasSuffix(".swift") {
    let source = try String(contentsOf: tests.appending(path: file), encoding: .utf8)
    for (index, line) in source.split(separator: "\n", omittingEmptySubsequences: false)
      .enumerated()
    where line.contains("import ") && !line.hasPrefix("//") && !line.hasPrefix(" ")
      && !allowed.contains(String(line))
    {
      refused.append("Tests/AcceptanceTests/\(file):\(index + 1): \(line)")
    }
  }
  #expect(
    refused == [],
    "an acceptance test imports what a site imports: TypedHTML (or its Raw SPI), Testing, Foundation, Synchronization; move a test of an internal to a unit test target"
  )
}

/// What ends the attributes and modifiers after an attribute: `import`, or a token that says it stands elsewhere.
private let afterAnAttribute: Set = [
  "import", "protocol", "class", "struct", "enum", "actor", "extension", "func", "var", "let",
  "init", "subscript", "typealias", "case", "{", ",",
]

/// Where a source turns the compiler's check of what threads share off, as `<line>: <what>`.
private func uncheckedSharing(_ source: String) -> [String] {
  let tokens = lex(source)
  return tokens.indices.compactMap { index in
    // A string token's text is its literal's.
    guard tokens[index].kind == .word else { return nil }
    let next = tokens[(index + 1)...].prefix(2).map(\.text)
    switch tokens[index].text {
    // `@`unchecked``, which the lexer reads as two tokens, is the same attribute.
    case "@unchecked", "`unchecked`": return "\(tokens[index].line): @unchecked"
    case "nonisolated" where next == ["(", "unsafe"]:
      return "\(tokens[index].line): nonisolated(unsafe)"
    case "@preconcurrency"
    where tokens[(index + 1)...].first(where: { afterAnAttribute.contains($0.text) })?.text
      == "import":
      return "\(tokens[index].line): @preconcurrency import"
    default: return nil
    }
  }
}

/// Decision 64, over every target, the tests and the tools too, which `sourceFindings` is not applied to.
@Test func theCompilerChecksWhatThreadsShareInEveryFile() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  var refused = uncheckedSharing(
    try String(contentsOf: root.appending(path: "Package.swift"), encoding: .utf8)
  ).map { "Package.swift:\($0)" }
  for folder in ["Sources", "Plugins", "Tests"] {
    let paths = try FileManager.default.subpathsOfDirectory(
      atPath: root.appending(path: folder).path)
    let files = paths.filter { $0.hasSuffix(".swift") && !$0.contains(".build/") }
    #expect(files != [], "\(folder) holds no Swift file")
    for file in files.sorted() {
      let source = try String(
        contentsOf: root.appending(path: "\(folder)/\(file)"), encoding: .utf8)
      refused += uncheckedSharing(source).map { "\(folder)/\(file):\($0)" }
    }
  }
  #expect(
    refused == [],
    "hold what threads share in a Mutex (import Synchronization) and delete the exemption")
}

@Test func eachWayToTurnTheCheckOfSharingOffIsFound() {
  let source = """
    @preconcurrency import Foundation
    @preconcurrency public import Dispatch
    @preconcurrency @unsafe @_spi(Raw) internal import TypedHTML
    final class Box: @unchecked Sendable {}
    final class Quoted: @`unchecked` Sendable {}
    nonisolated(unsafe) var shared = 0
    nonisolated let name = "@unchecked"
    @preconcurrency public protocol Old {}
    struct New: @preconcurrency Old {}
    import Testing
    """
  #expect(
    uncheckedSharing(source) == [
      "1: @preconcurrency import", "2: @preconcurrency import", "3: @preconcurrency import",
      "4: @unchecked", "5: @unchecked", "6: nonisolated(unsafe)",
    ])
}
