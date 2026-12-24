import SourceRules
import Testing

private func onlyInit(_ source: String) throws -> SwiftInit {
  let read = swiftInits(in: source)
  try #require(read.unread == [])
  return try #require(read.inits.count == 1 ? read.inits.first : nil, "\(read.inits)")
}

/// Each parameter's label, type and default as written: a closure, a string holding `)`, `,` or an interpolation, a
/// raw string, a type with `>` after a space, a comment, and a parameter list over several lines.
@Test func eachParameterIsReadAsWritten() throws {
  let found = try onlyInit(
    #"""
    public struct Card {
      public init(
        title text: Words,  // a comment
        filter: (Int) -> Bool = { $0 > 1 && ($0, 2) != (3, 4) },
        note: String = "a), b, \(x.map { ($0, 1) })",
        raw: String = #"\"#,
        table: Dictionary<String, [Int] > = [:],
        _ children: [any Flow] = []
      ) {
        self.text = text
      }
    }
    """#)
  #expect(
    found.parameters.map { "\($0.label): \($0.type)" + ($0.defaultValue.map { " = " + $0 } ?? "") }
      == [
        "title: Words",
        "filter: (Int) -> Bool = { $0 > 1 && ($0, 2) != (3, 4) }",
        #"note: String = "a), b, \(x.map { ($0, 1) })""#,
        ##"raw: String = #"\"#"##,
        "table: Dictionary<String, [Int] > = [:]",
        "_: [any Flow] = []",
      ])
  #expect(found.typePath == ["Card"])
  #expect(found.line == 2)
  #expect(!found.isUnavailable)
  #expect(found.declaration.hasPrefix("public init(\n"))
  #expect(found.declaration.hasSuffix("self.text = text\n  }"))
}

/// A string's text is no mark and no word of the code, whatever it is spelled as: a default of `","`, a body holding
/// `"#if"`, a deprecation whose message is `"unavailable"`.
@Test func aStringIsReadAsNoMarkOfAnInit() {
  let read = swiftInits(
    in: """
      public struct Widget {
        public init(separator: String = ",", close: String = ")", items: [String] = []) {}
        public init() { print("#if", "}") }
        @available(*, deprecated, message: "unavailable")
        public init(label: Words) {}
      }
      """)
  #expect(read.unread == [])
  #expect(
    read.inits.map { $0.parameters.map { "\($0.label) = \($0.defaultValue ?? "none")" } } == [
      [#"separator = ",""#, #"close = ")""#, "items = []"], [], ["label = none"],
    ])
  #expect(read.inits.map(\.isUnavailable) == [false, false, false])
}

/// An enum's case named `open` makes no init after it public.
@Test(arguments: [
  "case open(Int)", "case shut, open(Int)", "case open", "case shut, open", "case shut = 1, open",
])
func aCaseNamedOpenMakesNoInitPublic(cases: String) {
  let read = swiftInits(in: "public enum Door {\n  \(cases)\n  init(raw: Int) {}\n}\n")
  #expect(read.inits == [])
  #expect(read.unread == [])
}

/// Nor is a case's name part of the declaration after it, or a type's keyword.
@Test(arguments: ["case required, optional", "case prefix(String)", "case director, actor"])
func aCasesNameIsNoPartOfTheInitAfterIt(cases: String) {
  let read = swiftInits(
    in:
      "public enum Role {\n  \(cases)\n  static func f() {}\n  \(cases)\n  public init(x: Int) {}\n}\n"
  )
  #expect(read.typePaths == ["Role"])
  #expect(read.inits.map(\.declaration) == ["public init(x: Int) {}"])
}

/// A parameter's attribute is no part of its label, by its own name or by its module's too.
@Test(arguments: [
  ("@Wrapped", "@Clamped(to: 1)"), ("@Kit.Wrapped", "@Kit.Clamped<Int>(to: 1)"),
  ("@Mapped<(Int) -> Int>", "@Clamped<() -> Int>(to: 1)"),
])
func aParametersAttributeIsNotItsLabel(wrapped: String, clamped: String) throws {
  let found = try onlyInit(
    "public struct A {\n  public init(\(wrapped) label: Words, \(clamped) _ width: Int) {}\n}\n")
  #expect(found.parameters.map { "\($0.label): \($0.type)" } == ["label: Words", "_: Int"])
}

/// Swift keeps `actor` as a name, so a variable of that name declares no type, whatever word follows it.
@Test(arguments: [
  "let all = cast.map { actor in { actor } }",
  "func f() { guard let actor else { return } }",
  "func f() {\n  let lead = actor\n  return { lead }\n}",
  "func f() {\n  let lead = actor\n  do { try g(lead) } catch {}\n}",
  "func f() {\n  switch n {\n  case 1: lead = actor\n  default: break\n  }\n}",
  "let lead = actor\nrender { lead }",
  "let again = actor\nouter: for x in xs { g(x) }",
  "let lead =\n  actor\nrender { lead }",
  "let lead = star ??\n  actor\nrender { lead }",
  "let lead = on ? star : actor\nrender { lead }",
  "let lead = on\n  ? star\n  : actor\nrender { lead }",
  "let lead = try await actor\nrender { lead }",
  "let lead = open\n  actor\nrender { lead }",
])
func aVariableNamedActorDeclaresNoType(source: String) {
  #expect(swiftInits(in: source).typePaths == [])
}

/// Where a statement or a member begins, `actor` declares the type that the next line names, as Swift reads it.
@Test(arguments: [
  "actor\nBox {}",
  "public\nactor\nBox: Sendable {}",
  "@globalActor actor\nBox {}",
  "let n = 1\nactor\nBox {}",
  "let n = 1; actor\nBox {}",
  "let n = m!\nactor\nBox {}",
  "let all: Set<Int>\nactor\nBox {}",
  "let name = \"n\"\nactor\nBox {}",
  "func f() {}\nactor\nBox {}",
  "func f() { actor\n Box {} }",
  "let f = { (n: Int) in\n  actor\n  Box {}\n}",
  "func f() {\n  return\n  actor\n  Box {}\n}",
  "#if DEBUG\nactor\nBox {}\n#endif",
])
func anActorsNameMayStandOnTheLineBelow(source: String) {
  #expect(swiftInits(in: source).typePaths == ["Box"])
}

/// The actor that is passed over: after a ":" the reader does not tell a `case`'s label from a condition's second value.
@Test func anActorNamedOnTheLineBelowIsNotReadRightAfterALabel() {
  let source = "switch n {\ndefault:\n  actor\n  Box {}\n}"
  #expect(swiftInits(in: source).typePaths == [])
  #expect(swiftInits(in: source.replacing("actor\n", with: "actor")).typePaths == ["Box"])
}

/// A nested type's init carries its path, an extension's name counts as its type's, and every declared type's path is
/// listed; an attribute above the init is part of its declaration, and `unavailable` in one marks it.
@Test func aNestedInitCarriesItsTypePath() throws {
  let read = swiftInits(
    in: """
      public struct GlobalNav {
        public struct Link {
          @available(*, unavailable, message: "write a Words")
          public init(label: String) {}
        }
        enum Kind { case a }
      }
      extension GlobalNav.Link {
        public init(label: Words) {}
        init(hidden: Int) {}
      }
      """)
  #expect(read.inits.map(\.typePath) == [["GlobalNav", "Link"], ["GlobalNav", "Link"]])
  #expect(read.inits.map(\.isUnavailable) == [true, false])
  #expect(try #require(read.inits.first).declaration.hasPrefix("@available(*, unavailable"))
  #expect(read.typePaths == ["GlobalNav", "GlobalNav.Link", "GlobalNav.Kind"])
}

/// `class` before a parameter's own name is its label, and declares no type.
@Test func aKeywordLabellingAParameterDeclaresNoTypePath() throws {
  let read = swiftInits(
    in: "public struct Badge {\n  public init(class classes: [Class] = [], in box: Box) {}\n}\n")
  #expect(read.typePaths == ["Badge"])
  #expect(read.inits.map { $0.parameters.map(\.label) } == [["class", "in"]])
}

/// An init of an unavailable type, or extension, or of a type nested in one, is as uncallable as one marked itself.
@Test func anInitOfAnUnavailableTypeIsUnavailable() {
  let read = swiftInits(
    in: """
      @available(*, unavailable, message: "write Document(lang:head:body:)")
      public struct Html {
        public struct Part {
          public init(id: ID) {}
        }
        public init(lang: LanguageTag) {}
      }
      @available(*, unavailable) extension Alt {
        public init(text: String) {}
      }
      @available(macOS 26, *) public struct Page {
        public init(lang: LanguageTag) {}
      }
      """)
  #expect(
    read.inits.map { "\($0.typePath.joined(separator: ".")): \($0.isUnavailable)" } == [
      "Html.Part: true", "Html: true", "Alt: true", "Page: false",
    ])
}

/// A generic or failable public init, or one under or holding `#if`, is unread with its line and reason; a call of
/// `.init` or `self.init` is no declaration.
@Test func anInitTheReaderCannotReadIsUnreadAtItsLine() {
  let read = swiftInits(
    in: """
      public struct A {
        public init<T>(value: T) {}
        public init?(text: String) { self.init(value: text) }
        #if os(macOS)
        public init(mac: Int) {}
        #endif
        public init(flag: Bool) {
          #if DEBUG
          print(flag)
          #endif
        }
        public init(copy: A) { self = .init(flag: true) }
      }
      """)
  #expect(
    read.unread.map { "\($0.line): \($0.reason)" } == [
      "2: it has generic parameters",
      "3: it is failable (init?)",
      "5: it is declared under #if",
      "7: it holds #if",
    ])
  #expect(read.inits.map(\.line) == [12])
}
