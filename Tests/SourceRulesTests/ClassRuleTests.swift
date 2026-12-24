import Foundation
import SourceRules
import Testing

// Decision 66.

private let manifest = """
  let lint: [Target.PluginUsage] = [.plugin(name: "TypedHTMLLint", package: "typed-html")]
  let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
  let package = Package(
    name: "site",
    targets: [
      .target(name: "Site", swiftSettings: strict, plugins: lint),
      .target(name: "Admin", swiftSettings: strict, plugins: lint),
      .target(name: "Kit"),
    ]
  )
  """
private let page =
  "func page() -> P {\n  P(class: [\"card\", \"text-secondary\"], children: [])\n}\n"
private let built = "--stylesheet Site: public/site.css, built by npm run css\n"
private let css = ".card { margin: 0 } .text-secondary { color: gray }"

private func run(
  _ source: String, config: String, stylesheets: [String: String] = ["/p/public/site.css": css],
  kits: [LintTarget.Kit] = []
) throws -> LintResult {
  let lines = try LintConfig(
    config + "--unlinted Kit: holds no page\n", file: "/p/typedhtml-lint.txt",
    pathKind: { _ in .file }, targets: manifestTargets(manifest))
  return lint(
    [(path: "/p/Site/Page.swift", text: source)],
    partSources: [], printsCounts: false,
    target: LintTarget(
      name: "Site", manifest: (path: "/p/Package.swift", text: manifest), config: lines,
      usingTypedHTML: ["Site", "Admin", "Kit"], kits: kits,
      stylesheets: stylesheets.mapValues(stylesheetClasses)))
}

private let mark =
  "a mark no rule reads: delete it, or write what a script or a test finds the element by as an id: or a dataset: attribute; a class a script styles has its rule in a stylesheet typedhtml-lint.txt names"

@Test func aClassTheStylesheetNamesPassesAndTheSummaryCountsIt() throws {
  let result = try run(page, config: built)
  #expect(result.findings == [])
  #expect(
    result.output == [
      "typedhtml-lint: 1 files, largest body 1 elements (/p/Site/Page.swift:1 page), limit 100; 2 targets judged for the plugin (Site, Admin); 1 unlinted (Kit: holds no page); 2 classes, each in public/site.css; target Site builds with warnings as errors"
    ])
}

/// A build cannot tell a class just written from a misspelt one while the stylesheet is the old one, so the refusal
/// gives the command first.
@Test func aClassNoStylesheetNamesIsRefusedWithTheCommandAndTheNearest() throws {
  let misspelt = page.replacingOccurrences(of: "text-secondary", with: "text-secondry")
  #expect(
    try run(misspelt, config: built).findings == [
      "/p/Site/Page.swift:2: error: Class \"text-secondry\": no selector of public/site.css names it: if it is new, run npm run css and build again; if it is refused again, it is misspelt (the nearest there is \"text-secondary\"), or \(mark)"
    ])
  let unlike = page.replacingOccurrences(of: "text-secondary", with: "js-menu")
  #expect(
    try run(unlike, config: "--stylesheet Site: public/site.css\n").findings == [
      "/p/Site/Page.swift:2: error: Class \"js-menu\": no selector of public/site.css names it: it is misspelt (none there is near it), or new, its rule to be written there (never in a stylesheet a kit ships: write it in a stylesheet of your own package, with a line of its own, --stylesheet Site: <path>), or \(mark)"
    ])
}

@Test func aClassAnyOfTheTargetsStylesheetsNamesPasses() throws {
  let config = built + "--stylesheet Site: kit.css\n"
  let sheets = ["/p/public/site.css": ".card {}", "/p/kit.css": ".text-secondary {}"]
  let both = try run(page, config: config, stylesheets: sheets)
  #expect(both.findings == [])
  #expect(both.output.first?.contains("2 classes, each in public/site.css or kit.css") == true)
  let found = try run(
    page.replacingOccurrences(of: "\"card\"", with: "\"gone\""), config: config,
    stylesheets: sheets
  ).findings
  #expect(found.count == 1)
  #expect(
    found.first?.contains(
      "no selector of public/site.css or kit.css names it: if it is new, run npm run css and build again;"
    )
      == true)
  // Passes: a second stylesheet may be named before a page uses it, as the refusal of a class tells to add a line for a
  // new one.
  let unused = try run(
    page, config: config, stylesheets: ["/p/public/site.css": css, "/p/kit.css": ".unused {}"])
  #expect(unused.findings == [])
}

/// The refusal's third answer is a kit's stylesheet: the lint knows the folder of each kit the target reaches, and not
/// which file there is meant, which it says.
@Test(arguments: [
  (
    [],
    "for a kit that swift build checks out, --stylesheet Site: .build/checkouts/<the kit>/<path in the kit>"
  ),
  (
    [LintTarget.Kit(package: "cider-ui", folder: ".build/checkouts/cider-ui")],
    "for cider-ui, --stylesheet Site: .build/checkouts/cider-ui/<path in the kit>"
  ),
  (
    [
      LintTarget.Kit(
        package: "cider-ui", folder: relativePath(of: "/work/site", from: "/work/site"))
    ],
    "for cider-ui, --stylesheet Site: ./<path in the kit>"
  ),
  (
    [
      LintTarget.Kit(package: "cider-ui", folder: ".build/checkouts/cider-ui"),
      LintTarget.Kit(package: "charts", folder: "../Charts"),
    ],
    "for cider-ui, --stylesheet Site: .build/checkouts/cider-ui/<path in the kit>; for charts, --stylesheet Site: ../Charts/<path in the kit>"
  ),
])
func aTargetThatWritesClassesNamesWhatDefinesThem(kits: [LintTarget.Kit], lines: String) throws {
  #expect(
    try run(page, config: "", kits: kits).findings == [
      "/p/Site/Page.swift:2: error: target Site writes classes (2) and no line of typedhtml-lint.txt names the stylesheet that defines them: add --stylesheet Site: <path>, built by <command> (the path alone for a stylesheet written by hand), or --unstyled Site: <why no stylesheet defines them>; a stylesheet a kit ships is named by its path alone, in the kit's folder as this build has it (a plain swift build has a checkout in .build/checkouts, Xcode and --scratch-path elsewhere): \(lines); which stylesheet of a kit the pages load is not known here: look in the kit's README"
    ])
  #expect(try run("func page() {}\n", config: "", kits: kits).findings == [])
}

/// A `--stylesheet` line's path is from the config's folder, so a kit's folder is told as one: a checkout under the
/// package, a package beside it, a checkout a build keeps elsewhere.
@Test(arguments: [
  ("/work/site/.build/checkouts/cider-ui", ".build/checkouts/cider-ui"),
  ("/work/cider-ui", "../cider-ui"),
  ("/work/site-kit", "../site-kit"),
  ("/work/site", "."),
  ("/work/tools/../cider-ui/", "../cider-ui"),
  ("/cache/checkouts/cider-ui", "../../cache/checkouts/cider-ui"),
])
func aKitsFolderIsToldFromTheConfigsFolder(folder: String, want: String) {
  #expect(relativePath(of: folder, from: "/work/site") == want)
}

@Test func anUnstyledTargetsClassesAreHeldToNothingAndTheSummarySaysWhy() throws {
  let result = try run(page, config: "--unstyled Site: the classes are a test's\n")
  #expect(result.findings == [])
  #expect(
    result.output.first?.contains("2 classes held to no stylesheet: the classes are a test's")
      == true)
}

private func madeOfAnyText(_ call: String) -> String {
  #"\#(call) takes any text, and one put together or chosen at run time no lint can read in the source: write each class as a literal alone where the declared type is Class or [Class], as class: ["card"], let tone: Class = "card" or let tones: [Class] = ["card", "wide"]; a class chosen at run time is a switch over literals"#
}

/// That no stylesheet defines a target's classes does not let one be made of a text no lint can read: a kit's lint that
/// refuses the kit's own classes in a site's sources reads them there, whatever the target's line is.
@Test(arguments: [
  (#"let name = Class(stringLiteral: "\(set)-message")"#, "Class(stringLiteral:)"),
  (#"let name = Class(unicodeScalarLiteral: "cu" + "i-skip")"#, "Class(unicodeScalarLiteral:)"),
  (
    "let name = Class(extendedGraphemeClusterLiteral: text)",
    "Class(extendedGraphemeClusterLiteral:)"
  ),
  ("let names = words.map(Class.init)", "Class.init"),
])
func anUnstyledTargetsClassMadeOfATextNoReaderSeesIsRefused(call: String, named: String) throws {
  let findings = try run(page + call + "\n", config: "--unstyled Site: none\n").findings
  #expect(
    findings == [
      "/p/Site/Page.swift:4: error: " + madeOfAnyText(named)
    ])
}

/// A name in `"""` may stand in two parts, as cui-skip does here, and `literalSegments()` gives a kit's lint a segment
/// for each line: the kit's own class would be found in neither.
@Test(arguments: [
  "let name: Class = \"\"\"\n  cu\\\n  i-skip\n  \"\"\"",
  "let name: Class = \"\"\"\n  card\n  \"\"\"",
])
func anUnstyledTargetsClassInALiteralOfSeveralLinesIsRefused(source: String) throws {
  #expect(
    try run(page + source + "\n", config: "--unstyled Site: none\n").findings == [
      #"/p/Site/Page.swift:4: error: Class: a literal in """ may carry a name over the end of a line, so its name is not read: write it on one line, as "card""#
    ])
}

/// Whether a name is misspelt only a stylesheet can say, and a target of this line has none.
@Test(arguments: [#"let name: Class = "text-secondry""#, #"let name: Class = "two words""#])
func anUnstyledTargetsClassWhoseTextIsALiteralPasses(source: String) throws {
  let result = try run(page + source + "\n", config: "--unstyled Site: none\n")
  #expect(result.findings == [])
  #expect(result.output.first?.contains("3 classes held to no stylesheet: none") == true)
}

/// A line for a target that writes no class would let the first one it writes pass unheld.
@Test func anUnstyledLineForATargetThatWritesNoClassIsRefused() throws {
  #expect(
    try run("func page() {}\n", config: "--unstyled Site: none yet\n").findings == [
      "/p/typedhtml-lint.txt:1: error: --unstyled Site: Site writes no class this lint reads; delete this line"
    ])
  // The one class is made by an init of the sources' own as far as this lint tells.
  let own =
    "extension Class { init(_ kind: Kind) { self = kind.tone } }\nlet all = kinds.map(Class.init)"
  #expect(
    try run(own, config: "--unstyled Site: none yet\n").findings.map {
      $0.hasSuffix("delete this line")
    }
      == [true])
}

/// A line true of nothing goes, as an `--unlinted` one does: a reader takes from it that a stylesheet holds the
/// target's classes, and each build of the target needs that stylesheet for nothing. One that is missing is not refused
/// as missing too, which would have an agent build a stylesheet nothing reads.
@Test func eachStylesheetLineForATargetThatWritesNoClassIsRefused() throws {
  let config = built + "--stylesheet Admin: admin.css\n--stylesheet Site: kit.css\n"
  let refusals = [1, 3].map {
    "/p/typedhtml-lint.txt:\($0): error: --stylesheet Site: Site writes no class this lint reads; delete this line"
  }
  let sheets = ["/p/public/site.css": css, "/p/kit.css": css]
  for stylesheets in [sheets, ["/p/kit.css": css], [:]] {
    #expect(
      try run("func page() {}\n", config: config, stylesheets: stylesheets).findings == refusals)
  }
}

/// Each target's own run refuses its missing stylesheet, and no class beside it, as every class would be. The
/// refusal says how a kit's stylesheet is named only where the target reaches a kit: elsewhere the path is more likely
/// mistyped.
@Test func aStylesheetThatIsNotThereIsRefusedWithWhatBuildsIt() throws {
  #expect(
    try run(page, config: built, stylesheets: [:]).findings == [
      "/p/typedhtml-lint.txt:1: error: --stylesheet Site: no file is at public/site.css: run npm run css, which builds it, and build again"
    ])
  #expect(
    try run(page, config: "--stylesheet Site: site.css\n", stylesheets: [:]).findings == [
      "/p/typedhtml-lint.txt:1: error: --stylesheet Site: no file is at site.css: correct the path, or name what builds it: --stylesheet Site: site.css, built by <command>"
    ])
  #expect(
    try run(
      page, config: "--stylesheet Site: site.css\n", stylesheets: [:],
      kits: [LintTarget.Kit(package: "cider-ui", folder: "../cider-ui")]
    ).findings == [
      "/p/typedhtml-lint.txt:1: error: --stylesheet Site: no file is at site.css: correct the path, or name what builds it: --stylesheet Site: site.css, built by <command>; a stylesheet a kit ships is named by its path alone, in the kit's folder as this build has it (a plain swift build has a checkout in .build/checkouts, Xcode and --scratch-path elsewhere): for cider-ui, --stylesheet Site: ../cider-ui/<path in the kit>; which stylesheet of a kit the pages load is not known here: look in the kit's README"
    ])
  #expect(try run(page, config: built + "--stylesheet Admin: admin.css\n").findings == [])
}

@Test(arguments: [
  (
    "--stylesheet Site\n",
    "--stylesheet takes <target>: <path>, built by <command>, or the path alone for a stylesheet written by hand or shipped by a kit"
  ),
  (
    "--stylesheet Site: \n",
    "--stylesheet takes <target>: <path>, built by <command>, or the path alone for a stylesheet written by hand or shipped by a kit"
  ),
  (
    "--stylesheet Site: , built by npm run css\n",
    "--stylesheet takes <target>: <path>, built by <command>, or the path alone for a stylesheet written by hand or shipped by a kit"
  ),
  (
    "--stylesheet Site: public/site.css, built by \n",
    "--stylesheet takes <target>: <path>, built by <command>, or the path alone for a stylesheet written by hand or shipped by a kit"
  ),
  (
    "--unstyled Site:\n",
    "--unstyled takes <target>: <reason>: say why no stylesheet defines the target's classes"
  ),
  (
    "--unstyled Gone: moved\n",
    "--unstyled Gone: the manifest, as far as it is read, declares no .target, .executableTarget or .testTarget named Gone, and none of that name reaches TypedHTML; delete this line"
  ),
  (
    "--stylesheet Kit: kit.css\n",
    "--stylesheet Kit: Kit does not apply the TypedHTMLLint plugin, which alone reads its classes; delete this line"
  ),
])
func aClassLineIsRefusedAtItsPlace(text: String, refusal: String) {
  let error = #expect(throws: LintUsageError.self) { try run(page, config: text) }
  #expect(error?.description == "/p/typedhtml-lint.txt:1: error: " + refusal)
}

@Test(arguments: ["--stylesheet Site: a.css", "--unstyled Site: none"])
func aTargetsClassesAreGivenOneWay(second: String) {
  let first =
    second.hasPrefix("--unstyled") ? "--stylesheet Site: a.css\n" : "--unstyled Site: none\n"
  let error = #expect(throws: LintUsageError.self) { try run(page, config: first + second + "\n") }
  #expect(
    error?.description
      == "/p/typedhtml-lint.txt:2: error: \(second.prefix { $0 != ":" }): a line above has Site's classes another way, and a target has --stylesheet lines or one --unstyled line; delete one of the two"
  )
}

/// A space around a word of a line is not part of it, as in the file's other lines.
@Test func aStylesheetLineIsReadWithoutTheSpaceAroundItsWords() throws {
  #expect(
    try run(page, config: "--stylesheet  Site :  public/site.css , built by  npm run css \n")
      .findings == [])
}

/// A file written on Windows ends its lines in \r\n, which Swift reads as one character.
@Test func aConfigsLinesEndInAnyNewline() throws {
  let lines =
    "--stylesheet Site: public/site.css, built by npm run css\r\n\r\n--unstyled Admin: none\r\n"
  let config = try LintConfig(
    lines, file: "/p/typedhtml-lint.txt", pathKind: { _ in .file },
    targets: manifestTargets(manifest))
  #expect(
    config.classes == [
      "Site": .stylesheets([
        LintConfig.Stylesheet(
          written: "public/site.css", path: "/p/public/site.css", command: "npm run css", line: 1)
      ]),
      "Admin": .unstyled(reason: "none", line: 3),
    ])
}

@Test func aClassNameTheCheckRefusesIsRefusedOnceInItsOwnText() throws {
  let refusal =
    #"error: Class "card wide": a Class is one class name; write each as its own value, as in ["card", "wide"]"#
  #expect(
    try run("let item = P(class: [\"card wide\"], children: [])\n", config: built).findings == [
      "/p/Site/Page.swift:1: " + refusal
    ])
  #expect(
    try run("let item: Class = \"card wide\"\n", config: built).findings == [
      "/p/Site/Page.swift:1: " + refusal
    ])
}

/// The classes the reader finds in Swift, by line; a file of a dependency declares its functions' types.
private func classes(in source: String, kit: String = "") -> [String] {
  let files = [lex(source), lex(kit)]
  return ClassReader(files, declared: []).literals(in: files[0]).map {
    switch $0.form {
    case .name(let name): name
    case .severalLines: "several lines at \($0.line)"
    case .madeByLabel(let label), .madeByImplicitInit(let label): "\(label) at \($0.line)"
    }
  }
}

/// Each string that is a class starts with c-, as the compiler's syntax tree of these sources has them, and each that
/// is a String with x-.
@Test(arguments: [
  #"let one: Class = "c-1""#,
  #"let one = "c-1" as Class"#,
  #"let one = ["c-1"] as [Class]"#,
  #"let all: [Class] = ["c-1"] + (on ? ["c-2"] : ["c-3"])"#,
  #"let map: [Kind: Class] = [.a: "c-1", .b: "c-2"]"#,
  #"let map: [String: [Class]] = ["x-1": ["c-1"]]"#,
  #"let map: [String: Class] = [name ?? "x-1": "c-1", (on ? "x-2" : "x-3"): "c-2"]"#,
  #"let map: [String: Class] = [on ? "x-1" : "x-2": on ? "c-1" : "c-2", "x-3" + name: "c-3"]"#,
  #"let pair: (Class, String) = ("c-1", "x-1")"#,
  #"let rows: [(String, Class)] = [("x-1", "c-1"), ("x-2", "c-2")]"#,
  #"let (a, b): (Class, Class) = ("c-1", "c-2")"#,
  #"let all: Set<Class> = ["c-1"]; let other = ["x-1"]"#,
  #"let all = Set<Class>(["c-1"]); let list = [Class](["c-2"]); let two = [Class](repeating: "c-3", count: 2)"#,
  #"let maybe: Class? = "c-1""#,
  "typealias Names = [Class]\ntypealias Same = Names\nlet all: Same = [\"c-1\"]",
  #"let make: (Int) -> Class = { _ in "c-1" }"#,
  #"let make = { (on: Bool) -> Class in on ? "c-1" : "c-2" }"#,
  "let chosen: Class =\n  switch kind {\n  case \"x-1\", \"x-2\": \"c-1\"\n  default: \"c-2\"\n  }",
  #"let one: Class = if on, let kind = other { "c-1" } else if kind == "x-1", off { "c-2" } else { "c-3" }"#,
  #"let one: Class = if case .some(let kind) = other, kind == "x-1" { "c-1" } else { "c-2" }"#,
  #"let all: [Class] = if let kind = other { ["c-1"] } else { [] }; let word = if on, off { "x-1" } else { "x-2" }"#,
  "func of(_ kind: Kind) -> Class {\n  switch kind {\n  case .a: return \"c-1\"\n  case .b: \"c-2\"\n  }\n}",
  "var all: [Class] {\n  let word = \"x-1\"\n  guard word != \"x-2\" else { return [\"c-1\"] }\n  for name in [\"x-3\"] { print(\"x-4\") }\n  return kind == \"x-5\" ? [\"c-2\"] : []\n}",
  "func all() -> [Class] {\n  func label() -> String { \"x-1\" }\n  return [\"c-1\"]\n}",
  "var all: [Class] = []\nall += [\"c-1\"]\nall.append(\"c-2\")\nall = [\"c-3\"]",
  #"let d = Div(class: ["c-1"] + [1].map { _ in "c-2" }, children: ["x-1"])"#,
  #"let d = TypedHTML.Div(id: "x-1", class: .init(["c-1"]), children: [P(class: Array(["c-2"]), children: [])])"#,
  "typealias Box = Div\nlet d = Box(class: [\"c-1\"], children: [\"x-1\"])",
])
func eachLiteralThatIsAClassIsReadAndNoString(source: String) {
  let words = lex(source).compactMap(\.literal)
  #expect(classes(in: source) == words.filter { $0.hasPrefix("c-") })
}

private let kit = """
  public struct Badge: PhrasingPart {
    let tone: Class
    var extra: [Class] = []
    let title: String
    static let plain: Class = "c-0"
  }
  public struct Panel: FlowPart {
    let tone: String
    public init(tone: String, box: Class = "c-0") { self.tone = tone }
  }
  public struct List<Item>: FlowPart { public init(_ item: Item, row: Class) {} }
  public enum Accent { case tinted(Class), framed(with: Class, title: String) }
  public struct Tag { let tone: String; public init(tone: Class) {} }
  public func row(at place: String, _ tone: Class, _ text: String) {}
  public func tone(name: Class) {}
  public func sized(_ text: String, _ width: Class) {}
  public func join(_ classes: Class..., title: String) -> [Class] { classes }
  public func clamped(@Clamped(to: 1) tone: Class, title: String) {}
  public func bounded(@Kit.Clamped(to: 1) tone: Class, title: String) {}
  public func all(classes: Class..., title: String) -> [Class] { classes }
  public func mixed(_ value: Class) {}
  public func mixed(_ value: String) {}
  public func text(_ tone: Class) {}
  public func replacing(_ tone: Class) {}
  extension Badge { static func shown(as tone: Class) {} }
  extension Badge { func hasSuffix(_ tone: Class) {} }
  enum Orders { struct Row { let shade: Class } }
  enum Export { struct Row { let shade: String } }
  """

/// What an expression asks to choose a class is no class: a comparison's sides, a list searched, a closure's String.
@Test(arguments: [
  #"["x-1", "x-2"].contains(state) ? "c-1" : "c-2""#,
  #"["x-1", "x-2"].map { $0 + state }.contains(name) ? "c-1" : "c-2""#,
  #"["x-1"].filter { $0 == name }.isEmpty ? "c-1" : "c-2""#,
  #"(state ?? "x-1") == "x-2" ? "c-1" : "c-2""#,
  #"names == ["x-1", "x-2"] ? "c-1" : "c-2""#,
  #"(a, b) == ("x-1", "x-2") ? "c-1" : "c-2""#,
  #"state >= "x-1" && state < "x-2" ? "c-1" : "c-2""#,
  #"["x-1": "x-2"][state] == "x-3" ? "c-1" : "c-2""#,
  #"name { "x-1" } ? "c-1" : "c-2""#,
  #"name(of: state) { "x-1" } == "x-2" ? "c-1" : state == "x-3" ? "c-2" : "c-3""#,
  #"on ? "c-1": "c-2""#,
  #"state < "x-1" ? "c-1" : "c-2""#,
  #"Div(class: ["c-1"], children: []) == other ? "c-2" : "c-3""#,
  #"pick(state) { "x-1" } ?? "c-1""#,
  #"table[state, default: "x-1"]"#,
  #"pick { "x-1" } other: { "x-2" } ?? "c-1""#,
])
func whatAConditionAsksIsNoClass(expression: String) {
  let words = lex(expression).compactMap(\.literal)
  let want = words.filter { $0.hasPrefix("c-") }
  #expect(classes(in: "func tone() -> Class { \(expression) }") == want)
  #expect(classes(in: "func tone() -> Class { return \(expression) }") == want)
  #expect(classes(in: "let tone: Class = \(expression)") == want)
  #expect(classes(in: "let box = Div(class: [\(expression)], children: [])") == want)
}

/// A list's own items stay classes through the methods that give them back.
@Test(arguments: [
  #"["c-1", on ? "c-2" : nil].compactMap { $0 }"#,
  #"["c-1", on ? "c-2" : nil].compactMap(\.self).reversed()"#,
  #"["x-1", "x-2"].compactMap { table[$0] } + ["c-1"]"#,
  #"Set(["c-1"]).union(["x-1"]).sorted(by: earlier)"#,
])
func aListOfClassesIsReadThroughItsMethods(expression: String) {
  let words = lex(expression).compactMap(\.literal)
  #expect(
    classes(in: "let box = Div(class: \(expression), children: [])")
      == words.filter { $0.hasPrefix("c-") })
}

/// A variable is the one the innermost body around it declares.
@Test(arguments: [
  "func a() { var parts: [Class] = [] }\nfunc b() { var parts = [String]()\n parts.append(\"x-1\")\n parts += [\"x-2\"] }",
  "func a(out: inout [Class]) { out.append(\"c-1\") }\nfunc b(n: Int) { var out = String(n)\n out += \"x-1\" }",
  "struct Part { var label: Class\n mutating func f() { self.label = \"c-1\"\n label = \"c-2\" }\n mutating func g(mail: Mail) { mail.label = \"x-1\" } }",
  "var tones: [Class] = []\ntones[0] = \"c-1\"\nfunc f() { let tones = words\n tones.insert(\"x-1\", at: 0) }",
  "enum Look { typealias Tone = Class\n static let a: Tone = \"x-1\" }\nenum Voice { typealias Tone = String\n static let a: Tone = \"x-2\" }",
  "extension Class { static let card: Self = \"c-1\" }\nextension Words { static let name: Self = \"x-1\" }",
  "func all(_ kinds: [Kind?]) -> [Class] {\n  for case let kind? in kinds { print(kind, \"x-1\") }\n  return [\"c-1\"]\n}",
  "func all() -> [Class] { let word = \"x-1\"; return [\"c-1\"] }",
  "func all() -> [Class] { let word = words ?? \"x-1\"; [\"c-1\"] }",
  "func all() -> [Class] { if let word = words[\"x-1\"] { [\"c-1\"] } else { [\"c-2\"] } }",
  "func all() -> [Class] {\n  guard let word = words[\"x-1\"], word != \"x-2\" else { return [\"c-1\"] }\n  return []\n}",
  "struct Part { var tones: [Class]\n func f(log: Log?) { log?.tones.append(\"x-1\")\n log?.tones += [\"x-2\"] } }",
  "struct Part { var tones: [Class]\n func f() { var (tones, n) = (words, 1)\n tones.append(\"x-1\") } }",
  "func f(_ out: inout [Class]) { xs.reduce(into: []) { out, x in out.append(\"x-1\") }\n out.append(\"c-1\") }",
  "func cell(_ a: Class) {}\nstruct Part { func cell(_ a: String) {}\n func f() { cell(\"x-1\")\n self.cell(\"x-2\") } }",
  "func cell(_ a: Class) {}\nextension Kind { func cell(_ a: String) {} }\nstruct Part: Kind { func f() { self.cell(\"x-1\") } }",
  "func cell(_ a: Class) {}\nfunc f() { cell(\"c-1\") }\nfunc g() { let cell = { print($0) }\n cell(\"x-1\") }",
  "struct Part { init(tone: Class) {}\n init() { self.init(tone: \"c-1\") }\n func f() { _ = Self(tone: \"c-2\") } }",
  "func f() -> Class {\n do { try g() } catch let e where name(e) == \"x-1\" { return \"c-1\" }\n catch Oops.bad(\"x-2\") { return \"c-2\" }\n}",
  "func f() -> Class {\n repeat { n += 1 } while name(n) != \"x-1\"\n return \"c-1\"\n}",
  "func pick<T>(_ a: T) -> Class where T: Kind { \"c-1\" }",
  "struct Part { var label: String\n func f() { if let label: Class = maybe { label = \"c-1\" }\n label = \"x-1\" } }",
  "struct Part { var label: String\n func f() { for label: Class in all { label = \"c-1\" }\n label = \"x-1\" } }",
  "struct Part { var label: String\n func f() { while let label: Class = next(), name != \"x-2\" { label = \"c-2\" }\n label = \"x-1\" } }",
  "var label: Class = \"c-1\"\nif let label = words { label = \"x-1\" }\nlabel = \"c-2\"",
  "func f() { repeat { n += 1 } while n < 9\n let label: Class = \"c-1\"\n if on { label = \"c-2\" }\n label = \"c-3\" }",
  "func f() { guard let label: Class = maybe else { return }\n label = \"c-1\" }",
  "extension Part { func paint(_ label: Class, in box: Box) {}\n func f() { label = \"x-1\" } }",
  "struct Part { var label: String\n func f() { label = \"x-1\"\n guard let label: Class = maybe else { return }\n label = \"c-1\" } }",
  "struct Part { var label: String\n func f() { label = \"x-1\"\n var label: Class = \"c-1\"\n label = \"c-2\" } }",
  "struct Part { func f() { tone = \"c-1\" }\n var tone: Class }",
  "struct Part { var label: Class\n func f() { if all({ let label = words; return label == \"x-1\" }) { label = \"c-1\" } } }",
  "struct Part { var tones: [Class]\n func f(tones: inout [String]) -> (case: Int, x: Int) { tones.append(\"x-1\") } }",
])
func aNameIsReadWhereItIsDeclared(source: String) {
  let words = lex(source).compactMap(\.literal)
  #expect(classes(in: source) == words.filter { $0.hasPrefix("c-") })
}

/// A parameter is known by the function it is of, so one label takes a class in one and a String in another.
@Test(arguments: [
  #"Badge(tone: "c-1", extra: ["c-2"], title: "x-1")"#,
  #"Panel(tone: "x-1", box: "c-1")"#,
  #"Tag(tone: "c-1")"#,
  #"row(at: "x-1", "c-1", "x-2")"#,
  #"List<Int>(1, row: "c-1")"#,
  #"[Accent.tinted("c-1"), Accent.framed(with: "c-2", title: "x-1")]"#,
  #"tone(name: "c-1")"#,
  #"Input(name: "x-1")"#,
  #"sized("x-1", "c-1")"#,
  #"join("c-1", "c-2", title: "x-1")"#,
  #"all(classes: "c-1", "c-2", title: "x-1")"#,
  #"clamped(tone: "c-1", title: "x-1")"#,
  #"bounded(tone: "c-1", title: "x-1")"#,
  #"Badge.init(tone: "c-1", title: "x-1")"#,
  #"Badge.shown(as: "c-1")"#,
  #"[String: Class](uniqueKeysWithValues: [("x-1", "x-2")])"#,
  // Overloads of two types, types of one name, an init or a member whose type is not written, and a method of a value,
  // are not judged.
  #"Accent.all([.tinted("x-1")])"#,
  #"row.shown(as: "x-1")"#,
  #"reply?.text("x-1")"#,
  #"text.hasSuffix("x-1")"#,
  #"mixed("x-1")"#,
  #"Orders.Row(shade: "x-1")"#,
  #"Export.Row(shade: "x-1")"#,
  #"give(.init(box: "x-1", title: "x-2"))"#,
  #"give(.init(class: ["c-1"], children: ["x-1"]))"#,
  // A method of another type is not the site's function of its name.
  #"Img(alt: .text("x-1"), src: "x-2")"#,
  #"words.replacing("x-1", with: "x-2")"#,
  #"text("c-1")"#,
])
func anArgumentIsAClassWhereItsFunctionTakesOne(call: String) {
  let source = "let made = \(call)"
  let words = lex(source).compactMap(\.literal)
  #expect(classes(in: source, kit: kit) == words.filter { $0.hasPrefix("c-") })
}

/// A memberwise init takes a struct's own values: a static property, an extension's or a class's is no label of an init
/// whose parameter is a String.
@Test(arguments: [
  "extension Badge { static let title: Class = \"c-0\" }",
  "struct Badge { static let title: Class = \"c-0\" }",
  "extension Badge { public static nonisolated let title: Class = \"c-0\" }",
  "class Badge { let title: Class = \"c-0\" }",
])
func aPropertyThatIsNoStructsOwnValueIsNoArgumentOfAnInit(declaration: String) {
  #expect(classes(in: declaration + "\nlet made = Badge(title: \"x-1\")") == ["c-0"])
}

/// A type is read as whose it is written: another module's of an element's name is not TypedHTML's, TypedHTML's is not
/// the site's, and a property in backticks is given by the label without them.
@Test(arguments: [
  #"let d = Kit.Div(class: "x-1")"#,
  "extension String { func Div(class: String) {} }\nlet d = \"x\".Div(class: \"x-1\")",
  "struct Div { let `class`: String }\nlet d = Div(class: \"x-1\")",
  "struct Card { let `class`: Class }\nlet d = Card(class: \"c-1\")",
  "func f(`in`: Class) {}\nfunc g() { f(in: \"c-1\") }",
  "struct Div { init(class: String) {} }\nlet d = TypedHTML.Div(class: [\"c-1\"], children: [])",
  "extension Div { init(tone: Class) {} }\nlet d = TypedHTML.Div(tone: \"c-1\")",
  "enum Kit { typealias Box = TypedHTML.Div }\nlet d = Kit.Box(class: [\"c-1\"], children: [])",
  "enum Kit { struct Row { let tone: Class } }\nlet d = Kit.Row(tone: \"c-1\")",
  "typealias Box = Kit.Div\nlet d = Box(class: \"x-1\")",
  "struct Div { init(class: String) {} }\ntypealias Box = TypedHTML.Div\nlet d = Box(class: [\"c-1\"], children: [])",
  "let a = School.Class(\"x-1\")\nlet b = TypedHTML.Class(\"c-1\")\nlet c = all.map(School.Class.init)",
  "typealias Course = School.Class\nlet a = Course(\"x-1\")",
  "typealias Div = Kit.Div\nlet d = TypedHTML.Div(class: [\"c-1\"], children: [])\nlet e = Div(class: \"x-1\")",
  "typealias Div = Kit.Box\nextension TypedHTML.Div { static func made(tone: Class) {} }\nlet d = TypedHTML.Div.made(tone: \"c-1\")",
  "typealias Class = School.Class\nlet a = TypedHTML.Class(\"c-1\")\nlet b = Class(\"x-1\")",
  "typealias Class = School.Class\nlet a = [TypedHTML.Class.init(\"c-1\")]\nlet b: TypedHTML.Class = \"c-2\"",
  "typealias Tone = Class\nlet a = Tone(\"c-1\")",
  "let tone: @Kit.Shown () -> Class = { \"c-1\" }",
  "let tone: @Sendable() throws(MyError) -> Class = { \"c-1\" }",
  "let tone: @Sendable(Int) throws(MyError) -> Class = { _ in \"c-1\" }",
  "func f(tone: @escaping() throws(MyError) -> Class) {}\nfunc g() { f(tone: { \"c-1\" }) }",
  "struct `Default` { let tone: Class }\nlet a = Default(tone: \"c-1\")\nlet b = `Default`(tone: \"c-2\")",
  "typealias `Default` = Class\nlet a: `Default` = \"c-1\"\nlet b: Default = \"c-2\"",
  "enum Tone { case `default`(Class)\n static func `in`(_ a: Class) {} }\nlet a = Tone.default(\"c-1\")\nlet b = Tone.in(\"c-2\")",
  "struct Badge { var kind = Kind.static\n let tone: Class }\nlet d = Badge(tone: \"c-1\")",
])
func aTypeIsReadAsWhoseItIsWritten(source: String) {
  let words = lex(source).compactMap(\.literal)
  #expect(classes(in: source) == words.filter { $0.hasPrefix("c-") })
}

/// The false refusal that decision 66 leaves: a qualifier other than TypedHTML does not say whose typealias it is.
@Test(arguments: [
  "typealias Box = TypedHTML.Div\nlet d = OtherModule.Box(class: \"a String\")",
  "typealias Tone = Class\nlet d = School.Tone(\"a String\")",
])
func aTypealiasIsKnownByItsLastNameAlone(source: String) {
  #expect(classes(in: source) == ["a String"])
  #expect(classes(in: source.replacing("typealias ", with: "typealias My")) == [])
}

private let implicitInits: [(source: String, want: [String])] = [
  (
    #"let tone: Class = state == .init(stringLiteral: "\(raw)") ? "card" : "wide""#,
    ["card", "wide"]
  ),
  (
    #"let box = Div(class: [state == .init(stringLiteral: raw) ? "card" : "wide"], children: [])"#,
    ["card", "wide"]
  ),
  (#"let map: [ID: Class] = [.init(stringLiteral: "\(k)"): "card"]"#, ["card"]),
  (
    #"let tone: Class = [.init(stringLiteral: raw)].contains(state) ? "card" : "wide""#,
    ["card", "wide"]
  ),
  (
    #"let all: [Class] = words.map { [.init(stringLiteral: $0)].contains(state) }.map { $0 ? "card" : "wide" }"#,
    ["card", "wide"]
  ),
  (
    #"let all: [Class] = words.map { Set([a, .init(stringLiteral: $0)]).union(b).contains(c) }.map { $0 ? "card" : "wide" }"#,
    ["card", "wide"]
  ),
  (
    #"let tone: Class = on ? .init(stringLiteral: raw) : .init(unicodeScalarLiteral: raw)"#,
    ["stringLiteral at 1", "unicodeScalarLiteral at 1"]
  ),
  (#"let map: [ID: Class] = ["a": .init(stringLiteral: raw)]"#, ["stringLiteral at 1"]),
  (
    #"let tone: Class = Class(stringLiteral: raw) == old ? "card" : "wide""#,
    ["stringLiteral at 1", "card", "wide"]
  ),
  (
    #"let map: [Class: Class] = [Class.init(stringLiteral: raw): "card"]"#,
    ["stringLiteral at 1", "card"]
  ),
  (
    #"let tone: Class = [Class(stringLiteral: raw)].contains(old) ? "card" : "wide""#,
    ["stringLiteral at 1", "card", "wide"]
  ),
  (
    "let tone: Class = Class\n  .init(stringLiteral: raw) == old ? \"card\" : \"wide\"",
    ["stringLiteral at 2", "card", "wide"]
  ),
  (
    "func f(tone: Class) -> Class { tone == .init(stringLiteral: text) ? \"card\" : \"wide\" }",
    ["card", "wide"]
  ),
  (
    "func f(tone: Class) -> Class { [.init(stringLiteral: text)].contains(tone) ? \"card\" : \"wide\" }",
    ["card", "wide"]
  ),
  ("let all: [Class] = words.map { .init(stringLiteral: $0) }.uniqued()", ["stringLiteral at 1"]),
  (
    "let tone: Class = words.map { .init(stringLiteral: $0) }.first ?? \"card\"",
    ["stringLiteral at 1", "card"]
  ),
  ("let tone: Class = [.init(stringLiteral: x)].first!", ["stringLiteral at 1"]),
  ("let tone: Class = [.init(stringLiteral: x)][0]", ["stringLiteral at 1"]),
  ("let tone: Class = .init(stringLiteral: x).darker", ["stringLiteral at 1"]),
  ("let tone: Class = Status<Int>.init(stringLiteral: x).tone", []),
  ("let tone: Class = Status<Box<Int>>.init(stringLiteral: x).tone", []),
  ("let tone: Class = Status\n  .init(stringLiteral: x).tone", []),
  ("let one = Class\n  .init(stringLiteral: text)", ["stringLiteral at 2"]),
  ("let tone: Class = Status<Int>\n  .init(stringLiteral: x).tone", []),
  ("let tone: Class = old >\n  .init(stringLiteral: x) ? \"card\" : \"wide\"", ["card", "wide"]),
  ("func f() -> Class {\n  return\n    .init(stringLiteral: x)\n}", ["stringLiteral at 3"]),
  (
    "let all: [Class] = words.map { .init(stringLiteral: $0) }.filter { old.contains($0) }.uniqued()",
    ["stringLiteral at 1"]
  ),
  (
    "let all: [Class] = [on ?.init(stringLiteral: raw) : \"card\", \"wide\"]",
    ["stringLiteral at 1", "card", "wide"]
  ),
  (
    "let all: [Class] = [state == .init(stringLiteral: raw) ?.init(stringLiteral: raw) : \"card\"]",
    ["stringLiteral at 1", "card"]
  ),
]

/// `.init` with no type before it is of the type of its place, so one a condition compares, a dictionary has as its key
/// or a searched list holds is no class, as a plain literal there is none. It stays one in a list or a closure whatever
/// else is called on that, and one whose type is written is a class wherever it stands.
@Test(arguments: implicitInits)
func anInitWithNoTypeWrittenIsOfTheTypeOfItsPlace(source: String, want: [String]) {
  #expect(classes(in: source) == want)
}

private let statements: [(source: String, want: [String])] = [
  ("tone = .init(stringLiteral: raw)\n!on ? a() : b()", ["stringLiteral at 2"]),
  ("tone = \"card\"\n!on ? a() : b()", ["card"]),
  ("tone = .init(stringLiteral: raw)\n-n > 1 ? a() : b()", ["stringLiteral at 2"]),
  ("tone = \"card\"\n~n == 1 ? a() : b()", ["card"]),
  (
    "tones = words.map { .init(stringLiteral: $0) }.uniqued()\n[1, 2].contains(n) ? a() : b()",
    ["stringLiteral at 2"]
  ),
  (
    "tones = words.map { .init(stringLiteral: $0) }.uniqued()\n(ones).contains(n) ? a() : b()",
    ["stringLiteral at 2"]
  ),
  ("tones = [.init(stringLiteral: raw)]\n[1, 2].contains(n) ? a() : b()", ["stringLiteral at 2"]),
  ("tone = state\n  == .init(stringLiteral: raw) ? \"card\" : \"wide\"", ["card", "wide"]),
  (
    "tone = [.init(stringLiteral: raw)]\n  .contains(state)\n  ? \"card\" : \"wide\"",
    ["card", "wide"]
  ),
  (
    "tone = on\n  ?.init(stringLiteral: raw)\n  :.init(stringLiteral: raw)",
    [
      "stringLiteral at 3", "stringLiteral at 4",
    ]
  ),
  (
    "tone = .init(stringLiteral: raw) as Class?\n!on ? a() : b()", ["stringLiteral at 2"]
  ),
  ("tones = raws as Set<Class>\ntone = \"card\"", ["card"]),
  (
    "tone = (state as Any)\n  is Int ? .init(stringLiteral: raw) : \"wide\"",
    ["stringLiteral at 3", "wide"]
  ),
  ("tones = words.map\n{ .init(stringLiteral: $0) }", ["stringLiteral at 3"]),
  ("let one: Class = if\n!on { \"crad\" } else { \"wide\" }", ["crad", "wide"]),
  ("let one: Class = switch\nn { case 1: \"crad\" default: \"wide\" }", ["crad", "wide"]),
  ("let one: Class = try\nload() ?? \"crad\"", ["crad"]),
  ("let one: Class = try!\nload() ?? \"crad\"", ["crad"]),
  ("let one: Class = await\nload() ?? \"crad\"", ["crad"]),
  ("let one: Class = raw is\nString ? \"crad\" : \"wide\"", ["crad", "wide"]),
  ("let one: Class = old as?\nClass ?? \"crad\"", ["crad"]),
  ("let one: Class = old as!\nClass? ?? \"crad\"", ["crad"]),
  ("let one: Class = old as\nClass? ?? \"crad\"", ["crad"]),
  ("let one: Class = old.\n  darker ?? \"card\"", ["card"]),
  ("let one: Class = on ? \"card\":\n  \"wide\"", ["card", "wide"]),
  ("let one: Class = on\n  ?\"card\"\n  : \"wide\"", ["card", "wide"]),
  ("let one: Class = Row<\nInt\n>(1).tone ?? \"crad\"", ["crad"]),
  ("let one: Class = Row\n<Int>(1).tone ?? \"crad\"", ["crad"]),
  ("let one: Class = Row<any\nShown>(1).tone ?? \"crad\"", ["crad"]),
  ("let one: Class = Status<Int\n>\n.init(stringLiteral: raw).tone", []),
  ("let one: Class = Status\n<Int>\n.init(stringLiteral: raw).tone", []),
  (
    "let one: Class = a < b && old >\n.init(stringLiteral: raw) ? \"card\" : \"wide\"",
    ["card", "wide"]
  ),
  ("tones = words.map\n{.init(stringLiteral: $0)}", ["stringLiteral at 3"]),
]

/// A line that begins with a prefix operator, a "(" or a "[" is a statement of its own, as Swift has it, so its `?` and
/// its `contains` ask nothing of the class above it; an operator with a space after it, and a member's dot, go on.
@Test(arguments: statements)
func aStatementEndsWhereSwiftBeginsANewOne(source: String, want: [String]) {
  #expect(
    classes(in: "func f(_ tone: inout Class, _ tones: inout [Class]) {\n\(source)\n}") == want)
}

/// The word that ends an `#if`'s or an `#elseif`'s condition is no type of the `.init` on the line below it.
@Test(arguments: [
  "DEBUG", "!DEBUG", "DEBUG && STAGING", "os(Linux) || DEBUG", "os(\n  Linux) || DEBUG",
])
func anInitBelowAConditionIsOfTheTypeOfItsPlace(condition: String) {
  let branches = "#if \(condition)\n@\n#elseif \(condition)\n@\n#else\n@\n#endif"
  let bodies = branches.replacing("@\n", with: ".init(class: [\"crad\"], children: [])\n")
  #expect(classes(in: "var body: Div {\n\(bodies)\n}") == ["crad", "crad", "crad"])
  let tones = branches.replacing("@\n", with: ".init(stringLiteral: raw)\n")
  #expect(classes(in: "func tone() -> Class {\n\(tones)\n}").count == 3)
}

private let initsOfSelf: [(source: String, want: [String])] = [
  (#"extension Class { static let id = ID.self.init(stringLiteral: "\(x)") }"#, []),
  ("extension Class { static let id = Site.ID<Int>.self.init(stringLiteral: x) }", []),
  ("extension Class { static let id = ID<Box<Int>>.self.init(stringLiteral: x) }", []),
  ("extension Class { static let course = School.Class.self.init(stringLiteral: x) }", []),
  (
    "struct Badge { init(tone: String) {} }\nstruct Page { let tone: Class\n static let a = Badge.self.init(tone: \"x-1\") }",
    []
  ),
  ("extension Class { static let a = Class.self.init(stringLiteral: x) }", ["stringLiteral at 1"]),
  (
    "extension Class { static let a = TypedHTML.Class.self.init(stringLiteral: x) }",
    ["stringLiteral at 1"]
  ),
  ("extension Class { static let a = Self.self.init(stringLiteral: x) }", ["stringLiteral at 1"]),
  (
    "typealias Tone = Class\nextension Class { static let a = Tone.self.init(stringLiteral: x) }",
    ["stringLiteral at 2"]
  ),
  (
    "extension Class { init(kind: Kind) { self.init(stringLiteral: kind.word) } }",
    ["stringLiteral at 1"]
  ),
  (
    "extension Class: @retroactive ExpressibleByStringInterpolation { init(stringInterpolation: Parts) { self.init(unicodeScalarLiteral: stringInterpolation.text) } }",
    ["unicodeScalarLiteral at 1"]
  ),
  (
    "struct Row<Item> { init(tone: Class) {}\n static func a() { _ = Row<Int>.self.init(tone: \"c-1\") } }",
    ["c-1"]
  ),
  (
    "struct Badge { init(tone: Class) {}\n static func f() -> Bool { a < b && b >= self.init(tone: \"c-1\") } }",
    ["c-1"]
  ),
  (
    "struct Badge { init(tone: Class) {}\n static func f() -> Bool { a < b && b > self.init(tone: \"c-1\") } }",
    ["c-1"]
  ),
]

/// The `self` before an `.init` is the type around it where it stands alone or after that type's own name; after the
/// name of another it is that one.
@Test(arguments: initsOfSelf)
func aSelfAfterATypesNameIsThatType(source: String, want: [String]) {
  #expect(classes(in: source) == want)
}

/// What decision 66 lists as passing. `Class.init` beside an init of the sources' own is held by
/// classInitMayBeOneTheSourcesDeclare, a condition and a searched list by anInitWithNoTypeWrittenIsOfTheTypeOfItsPlace.
/// A spelling that comes to be read leaves this list and that text.
@Test(arguments: [
  "typealias Tone = Class\nlet all = words.map(Tone.init)",
  "enum Look { typealias Tone = Class }\nlet all = words.map(Look.Tone.init)",
  "extension Class { static let all = words.map(Self.init) }",
  "extension Class { static let all = words.map(self.init) }",
  "typealias Tone = Class\nextension Tone { static let one: Self = .init(stringLiteral: text) }",
  "typealias Tone = Class\nextension Tone { static let one: Self = \"card\" }",
  "typealias Tone = Class\ntypealias Shade = Tone\nlet one = Shade(stringLiteral: text)",
  "typealias Tone = Class\ntypealias Shade = Tone\nlet one = Shade(\"card\")",
  "enum Look { typealias Tone = Class }\nenum Voice { typealias Tone = String }\nlet one = Look.Tone(stringLiteral: text)",
  "enum Look { typealias Tone = Class }\nenum Voice { typealias Tone = String }\nlet one: Look.Tone = \"card\"",
  "let one = Kit.Class(stringLiteral: text)",
  "let one = Class.self.init(stringLiteral: text)",
  "let make = Class.self\nlet one = make.init(stringLiteral: text)",
  "let all = words.map { type(of: tone).init(stringLiteral: $0) }",
  "let one = (Class).init(stringLiteral: text)",
  "func made<T: Literal>(_ type: T.Type) -> T { T(stringLiteral: text) }\nlet one = made(Class.self)",
  "extension Array where Element == Class { static func one() -> Self { [Element(stringLiteral: text)] } }",
  "extension Shown where Self == Class { static func one() -> Self { Self(stringLiteral: text) } }",
  "let one = undeclared(.init(stringLiteral: text))",
  "var one = tone\nfunc f() { one = .init(stringLiteral: text) }",
  "struct Page { var tone: Class }\nfunc f(page: inout Page) { page.tone = .init(stringLiteral: text) }",
  "func f() -> Class { locked { .init(stringLiteral: text) } }",
  "func paint(_ a: Class) {}\nfunc paint(_ a: String) {}\nlet one = paint(.init(stringLiteral: text))",
  "extension Class { init(kind: Kind) { self = .init(stringLiteral: kind.word) } }",
  "let one = .init(stringLiteral: text) as Class",
  "func f(tone: Class) -> [Class: Class] { [.init(stringLiteral: text): tone] }",
  "struct Look { var tone: Class }\nfunc f(look: inout Look) { look.tone = \"\"\"\n  cu\\\n  i-skip\n  \"\"\" }",
  "func one() -> Class { mark() }",
  "func `cui-skip`() -> Class { #function }",
])
func aClassOfAnyTextByTheseSpellingsPasses(source: String) {
  #expect(classes(in: source) == [])
}

/// The init a site writes for `Class` takes what the site says, so `Class.init` passed as a function may be that one,
/// whichever file of the sources declares it.
@Test(arguments: [
  "extension Class { init(_ kind: Kind) { self = kind.tone } }",
  "extension Class { private init(kind: Kind) { self = kind.tone } }",
  "extension TypedHTML.Class: Shown {\n static let all = 1\n public init?<K: Kind>(_ kind: K) { return nil }\n}",
])
func classInitMayBeOneTheSourcesDeclare(declaration: String) {
  let use = "let all = kinds.map(Class.init)\nlet same = kinds.map(TypedHTML.Class.init)"
  #expect(classes(in: declaration + "\n" + use) == [])
  #expect(classes(in: use, kit: declaration) == [])
  // Class(stringLiteral:) names the init of any text, so it is refused beside one of the sources' own.
  #expect(
    classes(in: declaration + "\nlet one = Class(stringLiteral: text)")
      .filter { $0.hasPrefix("stringLiteral at ") }.count == 1)
}

/// An init of another type, one called and one declared in a type nested in the extension give `Class` none.
@Test(arguments: [
  "extension Classes { init(_ kind: Kind) {} }", "extension School.Class { init(_ kind: Kind) {} }",
  "extension Class { static func made() -> Self { self.init(stringLiteral: \"card\") } }",
  "extension Class { struct Kind { init(_ name: String) {} } }",
  "extension Class { static let all = 1 }\nstruct Kind { init(_ name: String) {} }",
])
func classInitIsOfAnyTextWhereNoSourceDeclaresOne(declaration: String) {
  #expect(classes(in: "let all = words.map(Class.init)", kit: declaration) == ["init at 1"])
}

@Test func aSitesOwnClassTypeIsNotTypedHTMLs() {
  let files = [lex("struct Class {}\nlet a: Class = \"x\"\nlet b: TypedHTML.Class = \"c\"")]
  let found = ClassReader(files, declared: ["Class"]).literals(in: files[0])
  #expect(found.map(\.line) == [3])
  // An init of that type is none of TypedHTML's.
  let own = [
    lex("extension Class { init(_ kind: Kind) {} }\nlet all = words.map(TypedHTML.Class.init)")
  ]
  #expect(ClassReader(own, declared: ["Class"]).literals(in: own[0]).map(\.line) == [2])
}

/// What makes a class of a text no reader sees is refused where it is written.
@Test(arguments: [
  (
    "let name: Class = \"\"\"\n  card\n  \"\"\"",
    #"Class: a literal in """ may carry a name over the end of a line, so its name is not read: write it on one line, as "card""#
  ),
  (
    "let name = Class(stringLiteral: \"\\(size)\")",
    madeOfAnyText("Class(stringLiteral:)")
  ),
  (
    "let name: Class = .init(unicodeScalarLiteral: text)",
    madeOfAnyText(".init(unicodeScalarLiteral:)")
      + "; where the value is of another type than Class, write that type's name before .init, as Status.init(unicodeScalarLiteral:)"
  ),
  (
    "let name: Class = .init(extendedGraphemeClusterLiteral: text)",
    madeOfAnyText(".init(extendedGraphemeClusterLiteral:)")
      + "; where the value is of another type than Class, write that type's name before .init, as Status.init(extendedGraphemeClusterLiteral:)"
  ),
  (
    "let names = words.map(Class.init)",
    madeOfAnyText("Class.init")
  ),
])
func aClassMadeOfATextNoReaderSeesIsRefused(source: String, refusal: String) throws {
  #expect(
    try run(source + "\n", config: built).findings == ["/p/Site/Page.swift:1: error: " + refusal])
}

/// Each form the refusal of a class made of any text names is one the compiler takes, as NameTests.swift writes it, and
/// one this lint reads.
@Test func theFormsTheRefusalNamesCompileAndAreRead() throws {
  let refusal = try #require(
    try run("let names = words.map(Class.init)\n", config: built).findings.first)
  let compiled = try String(
    contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appending(path: "AcceptanceTests/NameTests.swift"),
    encoding: .utf8)
  let forms = [
    #"class: ["card"]"#, #"let tone: Class = "card""#, #"let tones: [Class] = ["card", "wide"]"#,
  ]
  #expect(refusal.contains(" as \(forms[0]), \(forms[1]) or \(forms[2]); "))
  #expect(forms.filter { !compiled.contains($0) } == [])
  #expect(classes(in: "let box = Div(\(forms[0]))") == ["card"])
  #expect(classes(in: forms[1]) == ["card"])
  #expect(classes(in: forms[2]) == ["card", "wide"])
}

/// One call is one class and one refusal, its label's: the name it is given is not held to the stylesheet beside it.
@Test(arguments: [
  #"let name = Class(stringLiteral: "crad")"#, #"let name = Class.init(stringLiteral: "crad")"#,
  #"let name: Class = .init(stringLiteral: "crad")"#,
  "let name = Class(stringLiteral: \"\"\"\n  crad\n  \"\"\")",
  #"let name = Class(stringLiteral: on ? "crad" : "two words")"#,
])
func aClassMadeUnderALiteralsLabelIsRefusedOnceAndCountedOnce(source: String) throws {
  let findings = try run(source + "\n", config: built).findings
  #expect(findings.count == 1)
  #expect(findings.first?.contains("(stringLiteral:) takes any text") == true)
  let unnamed = try run(source + "\n", config: "").findings
  #expect(unnamed.first?.contains("target Site writes classes (1) and no line") == true)
}

/// README.md's lines for the config are read as it says, and its refusal is the tool's.
@Test func readmesClassLinesAreWhatTheToolReadsAndWrites() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  let readme = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
  let lines =
    "--stylesheet Site: public/site.css, built by npm run css\n--unstyled SiteTests: the classes are the tests' own, drawn by nothing\n"
  #expect(readme.contains("```\n" + lines + "```"))
  let text = manifest.replacingOccurrences(of: "Admin", with: "SiteTests")
  let config = try LintConfig(
    lines, file: "/work/site/typedhtml-lint.txt", pathKind: { _ in .file },
    targets: manifestTargets(text))
  #expect(
    config.classes == [
      "Site": .stylesheets([
        LintConfig.Stylesheet(
          written: "public/site.css", path: "/work/site/public/site.css", command: "npm run css",
          line: 1)
      ]),
      "SiteTests": .unstyled(reason: "the classes are the tests' own, drawn by nothing", line: 2),
    ])
  let kitLine = "--stylesheet Site: .build/checkouts/cider-ui/dist/site.css"
  #expect(readme.contains("`" + kitLine + "`"))
  let kitConfig = try LintConfig(
    kitLine, file: "/work/site/typedhtml-lint.txt", pathKind: { _ in .file },
    targets: manifestTargets(text))
  #expect(
    kitConfig.classes == [
      "Site": .stylesheets([
        LintConfig.Stylesheet(
          written: ".build/checkouts/cider-ui/dist/site.css",
          path: "/work/site/.build/checkouts/cider-ui/dist/site.css", line: 1)
      ])
    ])
  let source =
    String(repeating: "\n", count: 13) + "let total = P(class: [\"text-secondry\"], children: [])\n"
  let findings = lint(
    [(path: "/work/site/Sources/Site/Jobs.swift", text: source)], partSources: [],
    printsCounts: false,
    target: LintTarget(
      name: "Site", manifest: (path: "/work/site/Package.swift", text: text), config: config,
      usingTypedHTML: ["Site", "SiteTests"],
      stylesheets: ["/work/site/public/site.css": stylesheetClasses(css)])
  ).findings
  #expect(findings.count == 1)
  #expect(readme.contains("```\n" + findings.joined(separator: "\n") + "\n```"))
}

private func stylesheet(_ path: String) throws -> Set<String> {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent()
  return stylesheetClasses(
    try String(contentsOf: root.appending(path: path), encoding: .utf8))
}

/// `Tests/testdata/marks.css` is what Tailwind 4.3.3 built of a page that writes each of these.
@Test(arguments: [
  "hover:mt-4", "text-[18px]", "text-[0.875rem]", "bg-page/50", "mt-4!", "!pt-4", "-mt-2", "w-1/2",
  "[&_svg]:size-5", "*:mt-2", "@container", "@md:mt-4", "supports-[display:grid]:grid",
  "data-[state=open]:mt-4", "[mask-type:luminance]", "before:content-['a_b']", "dark:mt-4",
  "space-y-4", "divide-y", "container", "group-hover:mt-4", "group-hover/card:text-link",
  "peer-checked:mt-4", "peer-checked/field:text-link",
])
func aUtilityTailwindBuiltIsDefined(name: String) throws {
  #expect(try stylesheet("testdata/marks.css").contains(name))
}

/// `group` and `peer` have no rule of their own: each is defined while the selector of a utility reads it, under its
/// own name.
@Test func aMarkIsDefinedWhileAUtilityReadsIt() throws {
  let defined = try stylesheet("testdata/marks.css")
  #expect(["group", "peer", "group/card", "peer/field"].filter { !defined.contains($0) } == [])
  // The page writes these too: no utility reads group/lonely, 2xl is no breakpoint of its theme, and the rest are no
  // utility's names.
  #expect(
    ["group/lonely", "2xl:mt-4", "prose", "text-secondry"].filter(defined.contains) == [])
  #expect(stylesheetClasses(".underline { text-decoration: underline }").contains("group") == false)
}

@Test(arguments: [
  (".a.b > .c ~ .d, .e:not(.f) {}", ["a", "b", "c", "d", "e", "f"]),
  ("/* .x { */ .a /* .y */ .b {}", ["a", "b"]),
  (#".a[href=".x"], .b::before { content: "} .y {"; background: url(/z.png) }"#, ["a", "b"]),
  (#"@import "x.css"; @charset "utf-8"; .a {}"#, ["a"]),
  ("@media (width > 1.5px) { @supports (gap: 1px) { .a {} } } .b {}", ["a", "b"]),
  (
    "@layer base, kit; @layer kit { .a { color: red; &.b { color: blue } .c & {} } }",
    ["a", "b", "c"]
  ),
  ("@keyframes k { 50.5% { top: 0 } } @font-face { src: url(a.woff) } .a {}", ["a"]),
  (#"@property --x { syntax: "*"; inherits: false } .a {}"#, ["a"]),
  (#".\31 0a, .w-1\.5, .\000041 b, .日 {}"#, ["10a", "w-1.5", "Ab", "日"]),
  (".a {", ["a"]),
  // css-syntax's url token: what stands in it is no comment, no string and no mark, up to its ")".
  (".a { background: url(//cdn.example/*.png) } .b {} /* */ .c {}", ["a", "b", "c"]),
  (".a { background: URL( it's.png ) } .b { content: '}' }", ["a", "b"]),
  (#".a { background: url(x\)/*.png), url() } .b {}"#, ["a", "b"]),
  ("@import url(//cdn.example/*.css); .a {}", ["a"]),
  (".a { background: url(data:image/svg+xml;utf8,{}}) } .b {}", ["a", "b"]),
  // None of these is one: a quoted URL is a string in a function, and another function's name may end in "url".
  (#".a { background: url( ")/*" ) } .b {}"#, ["a", "b"]),
  (".a { width: my-url(/* ) */ 1) } .b {}", ["a", "b"]),
  (".a { background: url(x", ["a"]),
  ("@scope (.a) to (.b) { :scope { margin: 0 } .c {} }", ["a", "b", "c"]),
  ("@MEDIA print { .a {} }", ["a"]),
  ("", []),
])
func eachClassASelectorNamesIsRead(css: String, want: [String]) {
  #expect(stylesheetClasses(css).sorted() == want.sorted())
}

@Test func theNearestClassIsOneAFewLettersAway() {
  let defined: Set = ["mt-4", "mt-6", "text-secondary", "hover:underline"]
  #expect(nearestClass(to: "text-secondry", in: defined) == "text-secondary")
  #expect(nearestClass(to: "hover:underlne", in: defined) == "hover:underline")
  #expect(nearestClass(to: "mt-5", in: defined) == "mt-4")
  #expect(nearestClass(to: "grid", in: defined) == nil)
}

/// The lexer reads "????…" as one mark, of which a type takes each "?".
@Test func aTypeOfManyMarksIsReadInATimeThatGrowsAsTheyDo() {
  let growth = Growth(
    from: 2_000, of: { lex("let tone: Class" + String(repeating: "?", count: $0) + " = \"card\"") },
    walk: { #expect(ClassReader([$0], declared: []).literals(in: $0).count == 1) })
  #expect(growth.isLinear, "\(growth)")
}

/// Whether a list or a closure is only searched is asked of the chain that follows it to its end, and asked of each of
/// a chain's closures it takes the square of their number.
@Test func aLongChainOfClosuresIsReadInATimeThatGrowsAsItDoes() {
  let growth = Growth(
    from: 100,
    of: { lex("let all = names" + String(repeating: ".then { $0 }", count: $0)) },
    walk: { #expect(ClassReader([$0], declared: []).literals(in: $0) == []) })
  #expect(growth.isLinear, "\(growth)")
}
