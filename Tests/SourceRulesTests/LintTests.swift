import AttributeRules
import Foundation
import SourceRules
import Testing
import TypedHTML

// Decision 40.

private let usageLine =
  "usage: typedhtml-lint [--counts] [--parts-from <path>]... [--manifest <path> --target <name>] <path>..."

/// An option that takes a value is refused when the value is missing or is another option.
@Test(arguments: [["Tests", "--parts-from"], ["--parts-from", "--counts", "Sources"]])
func anOptionWithoutItsValueIsRefused(arguments: [String]) {
  let stands = arguments.count == 3 ? ", and --counts, an option, stands there" : ""
  #expect(
    throws: LintUsageError.commandLine(
      "--parts-from takes the path of a file or folder whose parts and type names count\(stands)")
  ) { try LintArguments(arguments) }
}

/// SwiftPM takes a target's name that begins with "-". What stands in the place of a value forgotten is an option.
@Test func aValueThatBeginsWithAHyphenIsTakenUnlessItIsAnOption() throws {
  let read = try LintArguments([
    "--manifest", "/p/Package.swift", "--target", "-Site", "--uses-typedhtml", "-Site",
    "--uses-typedhtml", "--Page", "--reaches", "-Site=kit", "/p/Site",
  ])
  #expect(read.target?.name == "-Site")
  #expect(read.usingTypedHTML == ["-Site", "--Page"])
  #expect(read.reaches.map(\.target) == ["-Site"])
  #expect(
    throws: LintUsageError.commandLine(
      "--target takes the name of the target the files are, and --manifest, an option, stands there"
    )
  ) { try LintArguments(["--target", "--manifest", "/p/Package.swift", "/p/Site"]) }
}

/// Each line of typedhtml-lint.txt that names a target names such a one too.
@Test func aConfigNamesATargetWhoseNameBeginsWithAHyphen() throws {
  let targets = manifestTargets(
    #"let package = Package(targets: [.target(name: "-Gen", path: "G"), .target(name: "-Site", plugins: ["TypedHTMLLint"])])"#
  )
  let config = try LintConfig(
    "--unlinted -Gen: a generator\n--stylesheet -Site: site.css\n",
    file: "/p/typedhtml-lint.txt", pathKind: pathKind, targets: targets)
  #expect(config.unlinted["-Gen"]?.reason == "a generator")
  #expect(
    config.classes["-Site"]
      == .stylesheets([LintConfig.Stylesheet(written: "site.css", path: "/p/site.css", line: 2)]))
}

@Test func aCommandLineWithNoPathGivesTheUsage() {
  let error = #expect(throws: LintUsageError.self) { try LintArguments(["--counts"]) }
  #expect(error?.description == usageLine)
}

@Test func theToolsArgumentsAreReadIntoTheRunsValues() throws {
  let plain = try LintArguments(["Sources", "Tests"])
  #expect(plain.paths == ["Sources", "Tests"])
  #expect(plain.printsCounts == false)
  #expect(plain.partsFrom == [])
  #expect(plain.target == nil)
  let plugin = try LintArguments([
    "--counts", "--manifest", "/p/Package.swift", "--parts-from", "/p/Kit", "--target", "Site",
    "--parts-from", "/p/Util", "--parts-from-list", "/p/parts.txt", "/p/Site",
  ])
  #expect(plugin.paths == ["/p/Site"])
  #expect(plugin.printsCounts == true)
  #expect(plugin.partsFrom == ["/p/Kit", "/p/Util"])
  #expect(plugin.partsFromLists == ["/p/parts.txt"])
  #expect(plugin.target?.name == "Site")
  #expect(plugin.target?.manifestPath == "/p/Package.swift")
}

/// The options a run takes from typedhtml-lint.txt alone, --help and a mistyped one are named, with the usage below.
@Test(arguments: ["--example", "--exclude", "--unlinted", "--config", "--help", "--limit"])
func anUnknownOptionIsNamedWithTheUsage(option: String) {
  let error = #expect(throws: LintUsageError.self) { try LintArguments([option, "x", "Sources"]) }
  #expect(error?.description == "typedhtml-lint: unknown option \(option)\n" + usageLine)
}

@Test func theConfigIsTheFileBesideTheManifest() {
  #expect(configPath(manifest: "/work/site/Package.swift") == "/work/site/typedhtml-lint.txt")
  #expect(configPath(manifest: "Package.swift") == "typedhtml-lint.txt")
}

private func pathKind(_ path: String) -> LintConfig.PathKind {
  switch path {
  case "/p/Site": .folder
  case "/p/Gone.swift": .missing
  default: .file
  }
}

/// Each line excludes the file it names, from the config's folder, with its reason; a blank line is no line.
@Test func aConfigExcludesEachFileItNamesWithItsReason() throws {
  let config = try LintConfig(
    "--exclude Site/Big.swift=a measurement, kept\n\n--exclude Site/Old.swift=moved\n",
    file: "/p/typedhtml-lint.txt", pathKind: pathKind, targets: [])
  #expect(
    config.excluded == ["/p/Site/Big.swift": "a measurement, kept", "/p/Site/Old.swift": "moved"])
}

@Test(arguments: [
  (
    "--example Kit/Card.swift\n",
    "/p/typedhtml-lint.txt:1: error: write one of: --exclude <path>=<reason>; --unlinted <target>: <reason>; --stylesheet <target>: <path>, built by <command>; --unstyled <target>: <reason>"
  ),
  (
    "--counts\n",
    "/p/typedhtml-lint.txt:1: error: write one of: --exclude <path>=<reason>; --unlinted <target>: <reason>; --stylesheet <target>: <path>, built by <command>; --unstyled <target>: <reason>"
  ),
  (
    "\n--exclude Site/Big.swift\n",
    "/p/typedhtml-lint.txt:2: error: --exclude takes <path>=<reason>: say why the file is left out"
  ),
  (
    "--exclude Site/Big.swift= \n",
    "/p/typedhtml-lint.txt:1: error: --exclude takes <path>=<reason>: say why the file is left out"
  ),
  (
    "--exclude Site/Big.swift=kept\n--exclude Gone.swift=moved\n",
    "/p/typedhtml-lint.txt:2: error: --exclude Gone.swift: no such file"
  ),
  (
    "--exclude Site=generated\n",
    "/p/typedhtml-lint.txt:1: error: --exclude Site is a folder; name each file"
  ),
  (
    "--exclude Site/Big.swift=a measurement\n\n--exclude ./Site//Big.swift=generated\n",
    "/p/typedhtml-lint.txt:3: error: --exclude ./Site//Big.swift: line 1 leaves that file out too, and one reason would be lost; delete one of the two"
  ),
])
func aConfigLineIsRefusedAtItsPlace(text: String, refusal: String) {
  let error = #expect(throws: LintUsageError.self) {
    try LintConfig(text, file: "/p/typedhtml-lint.txt", pathKind: pathKind, targets: [])
  }
  #expect(error?.description == refusal)
}

/// A run by hand in the package's folder, `--manifest Package.swift`, scans paths with no folder before them.
@Test func aConfigInTheCurrentFolderExcludesThePathAsTheRunScansIt() throws {
  let config = try LintConfig(
    "--exclude Sources/Site/Measured.swift=a fixture",
    file: configPath(manifest: "Package.swift"), pathKind: { _ in .file }, targets: [])
  #expect(config.excluded == ["Sources/Site/Measured.swift": "a fixture"])
}

private func site(config: LintConfig = .empty, stylesheets: [String: String] = [:]) -> LintTarget {
  let manifest =
    "let package = Package(name: \"site\", targets: [.target(name: \"Site\", swiftSettings: [.treatAllWarnings(as: .error)], plugins: [.plugin(name: \"TypedHTMLLint\", package: \"typed-html\")])])\n"
  return LintTarget(
    name: "Site", manifest: (path: "/p/Package.swift", text: manifest), config: config,
    usingTypedHTML: ["Site"], stylesheets: stylesheets.mapValues(stylesheetClasses))
}

private func brs(_ count: Int) -> String {
  Array(repeating: "Br()", count: count).joined(separator: ", ")
}

private let big = "func page() -> P {\n  P(children: [\(brs(100))])\n}\n"

/// An excluded file is not judged, and the summary names each, in the order the run read them, with its reason.
@Test func anExcludedFileIsLeftOutAndNamedWithItsReason() throws {
  let config = try LintConfig(
    "--exclude B.swift=generated\n--exclude A.swift=a fixture", file: "/p/typedhtml-lint.txt",
    pathKind: { _ in .file }, targets: [])
  let files = [
    (path: "/p/Page.swift", text: "func page() {}\n"), (path: "/p/A.swift", text: big),
    (path: "/p/B.swift", text: big),
  ]
  let result = lint(files, partSources: [], printsCounts: false, target: site(config: config))
  #expect(result.findings == [])
  #expect(
    result.output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; 2 excluded (/p/A.swift: a fixture; /p/B.swift: generated); 1 targets judged for the plugin (Site); target Site builds with warnings as errors"
    ])
}

/// A config beside `--manifest ./Package.swift`, or a line written `./…`, names the file a run of `Sources` or `.`
/// scans: both sides are compared with `.`, `..` and repeated `/` resolved.
@Test(arguments: ["Sources/Site/Big.swift", "./Sources/Site/Big.swift"])
func anExcludedPathMatchesHoweverEitherSideSpellsIt(scanned: String) throws {
  let config = try LintConfig(
    "--exclude ./Sources//Kit/../Site/Big.swift=a fixture",
    file: configPath(manifest: "./Package.swift"), pathKind: { _ in .file }, targets: [])
  let result = lint(
    [(path: scanned, text: big)], partSources: [], printsCounts: false,
    target: site(config: config))
  #expect(result.findings == [])
  #expect(
    result.output == [
      "typedhtml-lint: 0 files, largest body none, limit 100; 1 excluded (\(scanned): a fixture); 1 targets judged for the plugin (Site); target Site builds with warnings as errors"
    ])
}

/// A `..` a relative path starts with stays: it names a folder above the run's, not one of its own.
@Test func anExcludedPathKeepsTheParentStepsItStartsWith() throws {
  let config = try LintConfig(
    "--exclude ../../Shared/X.swift=a fixture", file: "typedhtml-lint.txt",
    pathKind: { _ in .file }, targets: [])
  let result = lint(
    [(path: "Shared/X.swift", text: "")], partSources: [], printsCounts: false,
    target: site(config: config))
  #expect(
    result.output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; 1 targets judged for the plugin (Site); target Site builds with warnings as errors"
    ])
}

@Test func aRunWithRefusalsPrintsNoSummary() {
  let result = lint(
    [(path: "Page.swift", text: big)], partSources: [], printsCounts: false, target: nil)
  #expect(result.findings.count == 1)
  #expect(result.output == [])
}

/// `--counts` lists bodies largest first, then by file and line.
@Test func countsListEqualBodiesByFileThenLine() {
  let body = "func f() {\n  _ = Hr()\n}\nfunc g() {\n  _ = Hr()\n}\n"
  let result = lint(
    [(path: "B.swift", text: body), (path: "A.swift", text: body)], partSources: [],
    printsCounts: true, target: nil)
  #expect(
    result.output.dropLast() == [
      "A.swift:1: f: 1", "A.swift:4: g: 1", "B.swift:1: f: 1", "B.swift:4: g: 1",
    ])
}

/// A file's refusals are in line order, whichever rule made each.
@Test func aFilesRefusalsAreInLineOrder() {
  let found = consumerLint("struct Badge: Phrasing {}\n" + big)
  #expect(
    found == [
      "Page.swift:1: error: " + node("Badge", "Phrasing"),
      "Page.swift:2: error: page builds 101 elements in one body (limit 100): split it into parts, each its own function",
    ])
}

@Test func theSummarySaysWhetherTheConsumerRulesRan() {
  let file = [(path: "Page.swift", text: "func page() {}\n")]
  #expect(
    lint(file, partSources: [], printsCounts: false, target: nil).output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; consumer rules off: no --target"
    ])
  #expect(
    lint(file, partSources: [], printsCounts: false, target: site()).output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; 1 targets judged for the plugin (Site); target Site builds with warnings as errors"
    ])
}

@Test func aRefusalNamesTheFirstPartItFinds() {
  let page = (path: "/p/Site/Page.swift", text: big)
  let zeta = (path: "/p/Site/Zeta.swift", text: "struct Zeta: FlowPart {\n  init() {}\n}\n")
  let alpha = (
    path: "/p/Site/Alpha.swift", text: "import TypedHTML\n\nstruct Alpha: PhrasingPart {}\n"
  )
  let card = (path: "/p/Kit/Card.swift", text: "public struct Card: FlowPart {}\n")
  func see(_ files: [(path: String, text: String)], partsFrom: [(path: String, text: String)])
    -> [String]
  {
    lint(files, partSources: partsFrom, printsCounts: false, target: nil).findings
  }
  let over =
    "/p/Site/Page.swift:1: error: page builds 101 elements in one body (limit 100): split it into parts, each its own function"
  // The scanned files by path, before the modules depended on.
  #expect(
    see([page, zeta, alpha], partsFrom: [card]) == [over + " (see /p/Site/Alpha.swift:3)"])
  #expect(see([page], partsFrom: [card]) == [over + " (see /p/Kit/Card.swift:1)"])
  #expect(see([page], partsFrom: []) == [over])
}

@Test func aPartOfAModuleDependedOnCountsWhereItIsCalled() {
  let page =
    "func page() -> Div {\n  Div(children: ["
    + Array(repeating: "Card()", count: 100).joined(separator: ", ") + "])\n}\n"
  let files = [(path: "Page.swift", text: page)]
  #expect(lint(files, partSources: [], printsCounts: false, target: nil).findings == [])
  let card = (
    path: "Kit/Card.swift", text: "public struct Card: FlowPart {\n  public init() {}\n}\n"
  )
  #expect(
    lint(files, partSources: [card], printsCounts: false, target: nil).findings == [
      "Page.swift:1: error: page builds 101 elements in one body (limit 100): split it into parts, each its own function (see Kit/Card.swift:1)"
    ])
}

/// A consumer's run: the plugin always gives a target. Its stylesheet defines card and wide, and a file of its own
/// writes a class, without which the stylesheet's line is refused. `kit` is a module it depends on (`--parts-from`).
private func consumerLint(_ source: String, target: Bool = true, kit: String? = nil) -> [String] {
  let sheet = LintConfig.Stylesheet(written: "site.css", path: "/p/site.css", line: 1)
  let styled = site(
    config: LintConfig(classes: ["Site": .stylesheets([sheet])]),
    stylesheets: [sheet.path: ".card, .wide {}"])
  let classed = (path: "Classed.swift", text: "let card: TypedHTML.Class = \"card\"\n")
  return lint(
    [(path: "Page.swift", text: source), classed],
    partSources: kit.map { [(path: "Kit/Kit.swift", text: $0)] } ?? [], printsCounts: false,
    target: target ? styled : nil
  ).findings
}

/// The reader of the types by which a class's place is told goes no deeper than `deepestType`, on a thread of any stack
/// and in a time that grows as the source does; a type of fewer is read.
@Test(arguments: ["[", "(", "Set<"])
func aTypeOfAnyDepthIsReadOnASmallStack(open: String) {
  let source = "let a: " + String(repeating: open, count: 20_000)
  #expect(onASmallStack { consumerLint(source) } == [])
  let growth = Growth(
    from: 100, of: { "let a: " + String(repeating: open, count: $0) },
    walk: { #expect(consumerLint($0) == []) })
  #expect(growth.isLinear, "\(growth)")
}

@Test func aClassInATypeOfSeveralIsStillRead() {
  let open = String(repeating: "[", count: 12)
  let close = String(repeating: "]", count: 12)
  let found = consumerLint("let a: \(open)Class\(close) = \(open)\"gone\"\(close)\n")
  #expect(found.count == 1, "\(found)")
  #expect(found.first?.hasPrefix("Page.swift:1: error: Class \"gone\": no selector of") == true)
}

/// A type that nests past the depth read is given up whole: what stands before that place in it says nothing either.
@Test(arguments: [
  ("(Class, DEEP) -> (String, Int)", "{ _, _ in (\"no-class\", 1) }"),
  ("(Class, DEEP)", "(\"no-class\", [])"), ("[Class: DEEP]", "[\"no-class\": []]"),
  ("Pair<DEEP, Class>", "[\"no-class\"]"), ("(DEEP, String) -> Class", "\"no-class\""),
])
func aTypeNestedTooDeepIsGivenUpWhole(type: String, given: String) {
  let deep = String(repeating: "[", count: 15) + "Int" + String(repeating: "]", count: 15)
  let type = type.replacingOccurrences(of: "DEEP", with: deep)
  #expect(consumerLint("func use(_ f: \(type)) {}\nlet used = use(\(given))\n") == [])
  #expect(consumerLint("let used: \(type) = \(given)\n") == [])
}

/// A source saved with Windows' line ends, or with a `\r` alone, is refused what it is refused with `\n`: a literal in
/// `"""` is of several lines, whose text no rule reads as one line's, and a comment hides nothing below it.
@Test(arguments: ["\n", "\r\n", "\r"])
func aSourceIsJudgedAlikeWhateverEndsItsLines(end: String) {
  let source = [
    "// a page", "let page = Div(lang: \"\"\"", "  en", "  \"\"\", id: \"a b\")",
    "let tone: Class = \"\"\"",
    "  card", "  \"\"\"", "let other: Class = \"gone\"", "",
  ].joined(separator: end)
  #expect(
    consumerLint(source) == [
      #"Page.swift:4: error: ID "a b": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#,
      #"Page.swift:5: error: Class: a literal in """ may carry a name over the end of a line, so its name is not read: write it on one line, as "card""#,
      "Page.swift:8: error: "
        + #"Class "gone": no selector of site.css names it: it is misspelt (none there is near it), or new, its rule to be written there (never in a stylesheet a kit ships: write it in a stylesheet of your own package, with a line of its own, --stylesheet Site: <path>), or a mark no rule reads: delete it, or write what a script or a test finds the element by as an id: or a dataset: attribute; a class a script styles has its rule in a stylesheet typedhtml-lint.txt names"#,
    ])
}

/// Decision 35: a source whose brackets do not match, as one is while it is written, is read to its end by every
/// reader, so that the build shows the compiler's error at the bracket and no tool that crashed. What stands above
/// the body that holds the bracket is read as it is written, but for a name declared below. That body may be given a
/// body size or a shape it has not, at a line above the bracket; and what stands below it may be misread, as the body may
/// run to the end of the file and its names hide the file's own. Both are let be, as such a file does not compile.
@Test(arguments: [
  "func f() { ]\n let x = 1 }",
  "func f() { ]\n x in y }",
  "func page(name: String) -> Div {\n  let title = name.uppercased())\n  let body = title\n}",
  "func page(name: String) -> Div {\n  let title = [name)\n  let body = [title]]\n  let last = 1\n}",
])
func aSourceWhoseBracketsDoNotMatchIsReadToItsEnd(source: String) {
  let source = "let tone: Class = \"gone\"\n" + source
  let found = consumerLint(source)
  #expect(found.count == 1, "\(found)")
  #expect(found.first?.hasPrefix("Page.swift:1: error: Class \"gone\": no selector of") == true)
  let tokens = lex(source)
  #expect(sourceFindings(tokens).filter { $0.line == 1 } == [])
  #expect(swiftInits(in: source).inits == [])
  #expect(declarations(in: tokens).isEmpty)
  #expect(manifestTargets(source) == [])
  #expect(warningsAsErrors(manifest: source, target: "Site") != .set)
}

/// A `<` that nothing closes ends with the list it stands in: the init is read, whether a `>` stands below it or none.
@Test(arguments: [
  "@Clamped<Int(to: 1) size: Int", "@Clamped<<Int(to: 1) size: Int",
  "size: Int, @Kit.Clamped<Int(to: 1)",
  "@Clamped<",
])
func anAttributesOpenAngleEndsWithItsParameterList(parameters: String) {
  let source = "public struct S {\n  public init(\(parameters)) {}\n}\n"
  #expect(consumerLint(source) == [])
  #expect(swiftInits(in: source).inits.map(\.line) == [2])
  let compared = source + "let isWide = 2 > 1\npublic struct T {\n  public init(width: Int) {}\n}\n"
  #expect(swiftInits(in: compared).inits.map(\.line) == [2, 6])
}

private let partFix = "conform to FlowPart (or PhrasingPart) and give its content"

private func node(
  _ name: String, _ conformance: String, verb: String = "conforms to", fix: String = partFix
)
  -> String
{
  "\(name) \(verb) \(conformance), whose content check() cannot see: \(fix)"
}

@Test(arguments: [
  (
    "struct Badge: Phrasing {\n  func render(into writer: inout HTMLWriter) {}\n}", 1,
    node("Badge", "Phrasing")
  ),
  ("import TypedHTML\n\nextension Icon: Flow {}", 3, node("Icon", "Flow")),
  (
    "public struct Title: Sendable, TypedHTML.Heading {}", 1,
    node(
      "Title", "Heading",
      fix:
        "write a function that returns the H1…H6 element, its children a PhrasingPart if they repeat"
    )
  ),
  (
    "enum Meta: Metadata {}", 1,
    node(
      "Meta", "Metadata",
      fix:
        "build its elements in a function returning [any Metadata] and give them to Head(children:)"
    )
  ),
  ("struct Box<T>: Node {}", 1, node("Box", "Node")),
  ("struct Box<T: Sequence<(Int) -> Void>, U>: Node {}", 1, node("Box", "Node")),
  ("final class Mixed: PhrasingOrHeading {}", 1, node("Mixed", "PhrasingOrHeading")),
  ("extension Kit.Badge: Flow {}", 1, node("Kit.Badge", "Flow")),
  (
    "struct Cell: TableCell {}", 1,
    node(
      "Cell", "TableCell",
      fix: "write a function that returns the Td or Th, and give it to Tr(cells:)")
  ),
  (
    "enum Choice: SelectOption {}", 1,
    node(
      "Choice", "SelectOption",
      fix:
        "write a function that returns the Option, Optgroup or Hr, and give it to Select(options:)")
  ),
  (
    "struct Icon: SVGContent {}", 1,
    node(
      "Icon", "SVGContent",
      fix:
        "write a function that returns the shapes, and give them to SVG(children:) or G(children:)")
  ),
  ("protocol Tile: Flow {}\nstruct Card: Tile {}", 1, node("Tile", "Flow", verb: "refines")),
])
func aNodeOfTheSitesOwnIsRefusedAtItsDeclaration(source: String, line: Int, want: String) throws {
  #expect(consumerLint(source) == ["Page.swift:\(line): error: \(want)"])
}

@Test(arguments: [
  "struct Card: FlowPart {\n  var content: [any Flow] { [] }\n}",
  "struct List<Item: Flow>: FlowPart {}",
  "extension Box: PhrasingPart where T: Phrasing {}",
  "func page() -> some Flow {\n  Div()\n}",
  "struct Other: Elsewhere.Flow {}",
  "final class Kit {\n  class func make() -> any Flow { Div() }\n}",
  "final class Card: Base<Phrasing> {}",
])
func aPartOrAConstraintIsNoNodeOfTheSitesOwn(source: String) throws {
  #expect(consumerLint(source) == [])
}

/// A protocol or type of the same name the site or a module it depends on declares is its own, not TypedHTML's;
/// written `TypedHTML.<name>`, it is TypedHTML's.
@Test(
  arguments: [
    ("protocol Node {}\nstruct Badge: Node {}", nil, [String]()),
    ("struct Badge: Node {}", "public protocol Node {}", []),
    (
      "protocol Node {}\nstruct Badge: TypedHTML.Node {}", nil,
      ["Page.swift:2: error: " + node("Badge", "Node")]
    ),
    (
      "struct Attribute {\n  init(name: String, value: String?) {}\n}\nlet a = Attribute(name: \"Color\", value: nil)",
      nil, []
    ),
    ("let a = DataAttribute(name: \"data-x\", value: \"y\")", "public struct DataAttribute {}", []),
    ("let d = Div(id: \"a b\")", "public struct Div {}", []),
    ("struct Div<T> where T: Sendable {}\nlet d = Div(id: \"a b\")", nil, []),
    (
      "extension Div {}\nlet d = Div(id: \"a b\")", nil,
      [
        #"Page.swift:2: error: ID "a b": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#
      ]
    ),
    (
      "struct Attribute {}\nlet a = TypedHTML.Attribute(name: \"Color\", value: nil)", nil,
      [
        #"Page.swift:2: error: Attribute name "Color": the HTML parser lowers a name (and gives SVG's its capitals back): write it as "color""#
      ]
    ),
  ] as [(String, String?, [String])])
func aNameTheSiteDeclaresIsItsOwn(source: String, kit: String?, want: [String]) throws {
  #expect(consumerLint(source, kit: kit) == want)
}

/// `class` before a parameter's own name is its label: the parameters after it are no inheritance clause.
@Test(arguments: [
  "", "@Kept ", "@Kept(to: 1) @Shown ", "@Kit.Kept ", "@Kit.Kept<Int>(to: 1) @Kit.Shown ",
])
func aKeywordLabellingAParameterDeclaresNoType(attributes: String) {
  #expect(
    consumerLint(
      """
      func badge(\(attributes)class classes: [Class] = [], children: [any Flow]) -> Div {
        Div(class: classes, children: children)
      }
      """) == [])
}

private func literalRefusals(_ expression: String) -> [String] {
  consumerLint("func page() {\n  _ = \(expression)\n}\n")
}

/// An element's `id:` literal, or a `class:` item, empty or holding whitespace.
@Test(arguments: [
  (
    "Div(id: \"\", children: [])",
    #"ID "": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#
  ),
  (
    "Div(id: \"main nav\")",
    #"ID "main nav": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#
  ),
  (
    "Div(children: [label()], id: \"\")",
    #"ID "": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#
  ),
  (
    "Div(class: [\"card\", \"wide card\"])",
    #"Class "wide card": a Class is one class name; write each as its own value, as in ["card", "wide"]"#
  ),
  (
    "Div(class: [\"\"])",
    #"Class "": a Class is one class name; write each as its own value, as in ["card", "wide"]"#
  ),
])
func anIDOrClassLiteralTheCheckRefusesIsRefusedByTheLint(expression: String, want: String) {
  #expect(literalRefusals(expression) == ["Page.swift:2: error: " + want])
}

/// An `Attribute` or `DataAttribute` name the HTML syntax or the data attribute names refuse.
@Test(arguments: [
  (
    "Attribute(name: \"x y\", value: nil)",
    #"Attribute name "x y": a name holds no space, quote, "<", ">", "/", "=", control character or noncharacter; write it as the parser reads it"#
  ),
  (
    "Attribute(name: \"pathLength\", value: \"1\")",
    #"Attribute name "pathLength": the HTML parser lowers a name (and gives SVG's its capitals back): write it as "pathlength""#
  ),
  (
    "DataAttribute(name: \"data-plan\", value: \"pro\")",
    #"DataAttribute name "data-plan": give the part after data-, in lowercase ASCII letters, digits, "-", "_" or ".""#
  ),
])
func anAttributeNameLiteralTheCheckRefusesIsRefusedByTheLint(expression: String, want: String) {
  #expect(literalRefusals(expression) == ["Page.swift:2: error: " + want])
}

/// An `attributes:` item naming what the element types (an attribute of its own, a global, aria, htmx, data-, an
/// event handler), with the fix for that element.
@Test(arguments: [
  (
    "Div(attributes: [Attribute(name: \"aria-label\", value: \"x\")])",
    "Div's attributes give aria-label: pass it as aria: ARIA(…)"
  ),
  (
    "Path(attributes: [Attribute(name: \"role\", value: \"img\")])",
    "Path's attributes give role, but Path takes no role or aria-* attribute"
  ),
  (
    "Meta(attributes: [Attribute(name: \"aria-label\", value: \"x\")])",
    "Meta's attributes give aria-label, but ARIA in HTML allows Meta no role or aria-* attribute"
  ),
  (
    "SVG(attributes: [Attribute(name: \"hx-get\", value: \"/x\")])",
    "SVG's attributes give hx-get, but SVG takes no htmx attributes"
  ),
  (
    "Meta(attributes: [Attribute(name: \"hx-get\", value: \"/x\")])",
    "Meta's attributes give hx-get, but Meta takes no htmx attributes"
  ),
  (
    "Form(attributes: [Attribute(name: \"hx-on:htmx:after-request\", value: \"x()\")])",
    "Form's attributes give hx-on:htmx:after-request, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"htmx:after-request\", …)"
  ),
  (
    "Form(attributes: [Attribute(name: \"hx-on::after-request\", value: \"x()\")])",
    "Form's attributes give hx-on::after-request, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"htmx:after-request\", …)"
  ),
  (
    "Form(attributes: [Attribute(name: \"hx-on-htmx-before-request\", value: \"x()\")])",
    "Form's attributes give hx-on-htmx-before-request, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"htmx:before-request\", …)"
  ),
  (
    "Form(attributes: [Attribute(name: \"hx-on--before-request\", value: \"x()\")])",
    "Form's attributes give hx-on--before-request, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"htmx:before-request\", …)"
  ),
  (
    "Form(attributes: [Attribute(name: \"hx-on-my-event\", value: \"x()\")])",
    "Form's attributes give hx-on-my-event, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"my-event\", …)"
  ),
  (
    "Form(attributes: [Attribute(name: \"hx-on:htmx-before-request\", value: \"x()\")])",
    "Form's attributes give hx-on:htmx-before-request, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"htmx:before-request\", …)"
  ),
  (
    "Form(attributes: [Attribute(name: \"hx-on::\", value: \"x()\")])",
    "Form's attributes give hx-on::, an event handler, which runs inline script: use a Script file, which adds the listener with addEventListener"
  ),
  (
    "Form(attributes: [Attribute(name: \"hx-on\", value: \"click: x()\")])",
    "Form's attributes give hx-on, an event handler, which runs inline script: use a Script file, which adds the listener with addEventListener"
  ),
  (
    "Div(attributes: [Attribute(name: \"hx-swap-oob\", value: \"true\")])",
    "Div's attributes give hx-swap-oob: pass it as hx: Hx(…)"
  ),
  (
    "Circle(r: 1, attributes: [Attribute(name: \"hx-disinherit\", value: \"*\")])",
    "Circle's attributes give hx-disinherit, but Circle takes no htmx attributes"
  ),
  (
    "Path(attributes: [Attribute(name: \"onclick\", value: \"go()\")])",
    "Path's attributes give onclick, an event handler, which runs inline script: use a Script file"
  ),
  (
    "Div(attributes: [Attribute(name: \"hx-get\", value: \"/x\")])",
    "Div's attributes give hx-get: pass it as hx: Hx(…)"
  ),
  (
    "Button(attributes: [Attribute(name: \"onclick\", value: \"go()\")])",
    "Button's attributes give onclick, an event handler, which runs inline script: use htmx (hx:) or a Script file"
  ),
  (
    "Div(attributes: [Attribute(name: \"data-plan\", value: \"pro\")])",
    "Div's attributes give data-plan: pass it as dataset: [DataAttribute(name:value:)]"
  ),
  (
    "Col(attributes: [Attribute(name: \"data-hx-get\", value: \"/\")])",
    "Col's attributes give data-hx-get, which htmx reads as hx-get, but Col takes no htmx attributes"
  ),
  (
    "let a = Attribute(name: \"data-hx-request\", value: \"{}\")",
    "an element's attributes give data-hx-request, which htmx reads as hx-request, which htmx evaluates as script where it begins with \"js:\" or \"javascript:\": use a Script file, which listens for htmx:configRequest and sets event.detail.timeout, .withCredentials or .headers"
  ),
  (
    "A(attributes: [Attribute(name: \"href\", value: \"/\")])",
    "A's attributes give href, which TypedHTML decides for A: pass it as href:"
  ),
  (
    "Div(attributes: [Attribute(name: \"title\", value: \"x\")])",
    "Div's attributes give title, which TypedHTML decides for Div: pass it as title:"
  ),
  (
    "Div(attributes: [Attribute(name: \"x-cloak\", value: nil), Attribute(name: \"title\", value: \"x\")])",
    "Div's attributes give title, which TypedHTML decides for Div: pass it as title:"
  ),
  (
    "SVG(attributes: [Attribute(name: \"viewbox\", value: \"0 0 1 1\")])",
    "SVG's attributes give viewbox, which the HTML parser reads as SVG's viewBox: pass it as viewBox:"
  ),
  (
    "TypedHTML.Div(attributes: [TypedHTML.Attribute(name: \"hx-post\", value: \"/x\")])",
    "Div's attributes give hx-post: pass it as hx: Hx(…)"
  ),
  (
    "[Attribute(name: \"hx-post\", value: \"/x\")]",
    "an element's attributes give hx-post: pass it as hx: Hx(…)"
  ),
  (
    "Card(attributes: [Attribute(name: \"class\", value: \"x\")])",
    "an element's attributes give class, which TypedHTML decides for every element: pass it as class:"
  ),
])
func anAttributeItemTheElementTypesIsRefused(expression: String, want: String) {
  #expect(literalRefusals(expression) == ["Page.swift:2: error: " + want])
}

/// Decision 53: in a site's sources too, each a trap on a value the code did not expect.
@Test(arguments: [
  ("Words(row.name)!", "a force unwrap (!)"), ("Head(title: Words(name)!)", "a force unwrap (!)"),
  ("Words(name)!.named(\"x\")", "a force unwrap (!)"), ("rows[0]!", "a force unwrap (!)"),
  ("row as! Album", "as!"), ("try! load()", "try!"),
])
func aForcedUnwrapCastOrTryIsRefused(expression: String, what: String) {
  #expect(
    literalRefusals(expression) == [
      "Page.swift:2: error: \(what): "
        + #"it ends the server's process on a value it did not expect, and every request with it: unwrap with if let or ?? (Words(text) ?? "what shows when it is blank"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text), cast with as?, and catch a throw (TypedHTML's decision 53)"#
    ])
}

@Test(arguments: [
  "Words(name) ?? \"Untitled\"",
  "Words(name)?.named(\"x\")",
  "Words(name) != nil",
  "!rows.isEmpty && !(a == b)",
  "Div(id: \"\\(prefix)-x\")",
  "Div(id: \"main \" + suffix)",
  "Div(id: flag ? id : \"\")",
  "Div(id: \"\"\"\n    a b\n    \"\"\")",
  "Kit.Div(id: \"a b\")",
  "Div(class: [prefix + \" wide\"])",
  "Card(class: [\"a b\"])",
  "Div(attributes: base + [Attribute(name: \"title\", value: \"x\")])",
  "Card(id: \"\")",
  "Div(attributes: [Attribute(name: \"hx-ext\", value: \"sse\"), Attribute(name: \"x-cloak\", value: nil)])",
  "Path(attributes: [Attribute(name: \"tabindex\", value: \"0\")])",
  "Circle(r: 1, attributes: [Attribute(name: \"hx-swap-oob\", value: \"true\")])",
  "[Attribute(name: \"hx-swap-oob\", value: \"true\")]",
  "[Attribute(name: \"hx-preserve\", value: \"true\")]",
  "Link(href: \"/map.css\", attributes: [Attribute(name: \"hx-preserve\", value: \"true\")])",
  "DataAttribute(name: \"plan\", value: \"pro\")",
  "Div(id: \"jobs\", class: [\"card\", \"wide\"])",
])
func aLiteralTheRenderTakesOrTheRuleCannotReadPasses(expression: String) throws {
  #expect(consumerLint("func page() {\n  _ = \(expression)\n}\n") == [])
}

/// TypedHTML's own sources and tests declare nodes and write refused literals on purpose, and the gate's run of them
/// gives no target.
@Test func theConsumerRulesApplyOnlyInARunGivenATarget() throws {
  let source =
    "private struct Badge: Phrasing {}\nlet a = Div(attributes: [Attribute(name: \"aria-label\", value: \"x\")])\n"
  #expect(consumerLint(source, target: false) == [])
  #expect(
    consumerLint(source) == [
      "Page.swift:1: error: " + node("Badge", "Phrasing"),
      "Page.swift:2: error: Div's attributes give aria-label: pass it as aria: ARIA(…)",
    ])
}

/// A protocol TypedHTML adds that refines `Node` needs its fix written before the lint refuses it.
@Test func eachNodeProtocolHasItsFix() {
  #expect(Set(nodeProtocolFixes.keys) == nodeProtocolNames)
}

/// The lint's refusal of a literal and the library's refusal of it are one function's text (`AttributeRules`), so the
/// build says what `check()` would: here of one literal for each such function, whose names are read from its source.
@Test func aLiteralTheLintRefusesIsRefusedByTheLibraryWithTheSameText() throws {
  let place: StaticString = "Page.swift"
  func div(
    id: ID? = nil, class classes: [Class] = [], hx: Hx? = nil, lang: LanguageTag? = nil,
    dataset: [DataAttribute] = [], attributes: [Attribute] = []
  ) -> Div {
    Div(
      id: id, class: classes, lang: lang, hx: hx, dataset: dataset, attributes: attributes,
      children: [], fileID: place, line: 2)
  }
  let rows:
    [(function: String, refusal: RefusalText?, literal: String, node: any Node, path: String)] = [
      (
        "wordsRefusal", wordsRefusal(""), #"Div(title: "")"#,
        Div(title: "", children: [], fileID: place, line: 2), "div"
      ),
      ("idRefusal", idRefusal("a b"), #"Div(id: "a b")"#, div(id: "a b"), "div#a b"),
      ("classRefusal", classRefusal("a b"), #"Div(class: ["a b"])"#, div(class: ["a b"]), "div"),
      (
        "languageTagRefusal", languageTagRefusal("en US"), #"Div(lang: "en US")"#,
        div(lang: "en US"), "div"
      ),
      (
        "formNameRefusal", formNameRefusal("isindex"), #"Input(name: "isindex")"#,
        Input(name: "isindex", fileID: place, line: 2), "input"
      ),
      (
        "urlRefusal", urlRefusal("javascript:x"), #"A(href: "javascript:x")"#,
        A(href: "javascript:x", children: ["x"], fileID: place, line: 2), "a"
      ),
      (
        "attributeNameRefusal", attributeNameRefusal("x y", value: nil, element: nil),
        #"Div(attributes: [Attribute(name: "x y", value: nil)])"#,
        div(attributes: [Attribute(name: "x y", value: nil, fileID: place, line: 2)]), "div"
      ),
      (
        "dataAttributeNameRefusal", dataAttributeNameRefusal("Plan"),
        #"Div(dataset: [DataAttribute(name: "Plan", value: "x")])"#,
        div(dataset: [DataAttribute(name: "Plan", value: "x", fileID: place, line: 2)]), "div"
      ),
      (
        "attributeRefusal", attributeRefusal("hx-on:click", value: "go()", element: "Div"),
        #"Div(attributes: [Attribute(name: "hx-on:click", value: "go()")])"#,
        div(attributes: [Attribute(name: "hx-on:click", value: "go()", fileID: place, line: 2)]),
        "div"
      ),
      (
        "datasetRefusal", datasetRefusal("hx-post", value: "/x", element: "Div"),
        #"Div(dataset: [DataAttribute(name: "hx-post", value: "/x")])"#,
        div(dataset: [DataAttribute(name: "hx-post", value: "/x", fileID: place, line: 2)]), "div"
      ),
      (
        "hxTriggerFilterRefusal", hxTriggerFilterRefusal("x/2"),
        #"Div(hx: Hx(trigger: [HxTrigger(.input, filter: "x/2")]))"#,
        div(hx: Hx(trigger: [HxTrigger(.input, filter: "x/2", fileID: place, line: 2)])), "div"
      ),
      (
        "hxTriggerRawRefusal", hxTriggerRawRefusal("click[x/2]"),
        #"Div(hx: Hx(trigger: [.raw("click[x/2]")]))"#,
        div(hx: Hx(trigger: [.raw("click[x/2]", fileID: place, line: 2)])),
        "div"
      ),
      (
        "hxSyncSelectorRefusal", hxSyncSelectorRefusal("a:hover"),
        #"Div(hx: Hx(sync: HxSync(.css("a:hover"), strategy: .abort)))"#,
        div(hx: Hx(sync: HxSync(.css("a:hover"), strategy: .abort), fileID: place, line: 2)), "div"
      ),
      (
        "hxParamRefusal", hxParamRefusal("none", opensOnly: true, isAlone: true),
        #"Div(hx: Hx(params: .only(["none"])))"#,
        div(hx: Hx(params: .only(["none"]), fileID: place, line: 2)), "div"
      ),
      (
        "hxQuestionRefusal", hxQuestionRefusal("unset"), #"Div(hx: Hx(confirm: "unset"))"#,
        div(hx: Hx(confirm: "unset", fileID: place, line: 2)), "div: Hx confirm"
      ),
      (
        "hxPushURLRefusal", hxPushURLRefusal("true"), #"Div(hx: Hx(pushURL: .url("true")))"#,
        div(hx: Hx(pushURL: .url("true"), fileID: place, line: 2)), "div"
      ),
    ]
  for row in rows {
    let text = try #require(row.refusal, "\(row.function) takes the value").withValue
    #expect(literalRefusals(row.literal) == ["Page.swift:2: error: " + text], "\(row.function)")
    #expect(
      row.node.check().map(\.withValue) == ["Page.swift:2: \(row.path): " + text], "\(row.function)"
    )
  }
  let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appending(path: "Sources/AttributeRules")
  let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    .filter { $0.hasSuffix(".swift") }
  let functions = try files.flatMap {
    try String(contentsOf: folder.appending(path: $0), encoding: .utf8)
      .matches(of: /\npackage func (\w+Refusal)\(/).map { String($0.output.1) }
  }
  #expect(
    rows.map(\.function).sorted() == functions.sorted(),
    "give each function of Sources/AttributeRules that refuses a value a row: its refusal of one, the literal and the node"
  )
}

/// The htmx names the library and the lint refuse are the ones `Hx` writes, every field and verb set.
@Test func theRefusedHtmxNamesAreTheOnesHxWrites() {
  let full = Div(
    id: "jobs",
    hx: Hx(
      request: .post("/save"), target: .closest("tr"), swap: HxSwap(.outerHTML),
      trigger: [HxTrigger(.submit)], select: "main", vals: ["a": "1"], confirm: "Sure?",
      indicator: [.find(".spinner")], pushURL: .false, boost: false, disabledElt: [.this],
      include: [.closest("form")], params: .noParams, headers: ["X": "y"],
      sync: HxSync(.closest("form"), strategy: .abort), swapOOB: .bySelector(.beforeend, "ul"),
      disinherit: .all, preserve: true),
    children: []
  ).render().html
  let verbs = [HxRequest.get("/a"), .put("/a"), .patch("/a"), .delete("/a")].map {
    Div(hx: Hx(request: $0), children: []).render().html
  }
  let written = ([full] + verbs).flatMap { html in
    html.split(separator: " ").compactMap { word in
      word.hasPrefix("hx-") ? word.split(separator: "=").first.map(String.init) : nil
    }
  }
  #expect(Set(written) == hxAttributeNames)
}

/// Decision 49: `HxInherited`'s cases are the attributes whose pinned page says "is inherited".
@Test func theAttributesDisinheritNamesAreThePinnedPagesInheritedOnes() throws {
  let pages = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("spec/htmx")
  let inherited = try FileManager.default.contentsOfDirectory(atPath: pages.path)
    .filter { $0.hasPrefix("hx-") }
    .compactMap { file -> String? in
      let name = String(file.dropLast(".html".count))
      let html = try String(contentsOf: pages.appendingPathComponent(file), encoding: .utf8)
      let text = html.replacing(#/<[^>]*>/#, with: "")
      return text.contains("\(name) is inherited") ? name : nil
    }
  let cases: [HxInherited] = [
    .target, .swap, .select, .vals, .confirm, .indicator, .pushURL, .boost, .disabledElt,
    .include, .params, .headers, .sync,
  ]
  let declared = try declaredCases(ofEnum: "HxInherited", in: "Hx.swift")
  #expect(cases.map { "\($0)" } == declared, "give cases each case HxInherited declares")
  let written = Div(hx: Hx(disinherit: .only(cases)), children: []).render().html
  let names = try #require(written.split(separator: "\"").dropFirst().first, "\(written)")
  #expect(names.split(separator: " ").map(String.init).sorted() == inherited.sorted())
}

/// Decision 55: a blank literal where an init takes Words, which the init would refuse.
@Test(
  arguments: [
    ("Hx(confirm: \"\")", wordsRefusal("")), ("Head(title: \" \")", wordsRefusal(" ")),
    ("Div(title: \"\", children: [])", wordsRefusal("")), ("ARIA(label: \"\")", wordsRefusal("")),
    // Decision 57: a literal of a full-width space is as blank as "".
    ("Head(title: \"\u{3000}\")", wordsRefusal("\u{3000}")),
  ] as [(String, RefusalText?)])
func aBlankWordsLiteralIsRefused(expression: String, want: RefusalText?) throws {
  let text = try #require(want, "the library takes the value itself").withValue
  #expect(literalRefusals(expression) == ["Page.swift:2: error: " + text])
}

/// TypedHTML's own `Html` only names a fix and never compiles, so an `Html` that does is another module's.
@Test func aLiteralOfAnUnavailableTypesNameIsNotJudged() {
  #expect(literalRefusals("Html(lang: \"not a tag\")") == [])
}

/// `DataAttribute(name:value:)` takes a String as well, which a literal is, and `data-x=""` is valid.
@Test(arguments: [
  "Hx(confirm: \"Delete?\")", "Input(value: \"\")", "Div(children: [\"\"])",
  "DataAttribute(name: \"stack\", value: \"\")",
])
func aWrittenWordsLiteralOrAnotherBlankStringPasses(expression: String) {
  #expect(literalRefusals(expression) == [])
}

/// Decision 56: a page handles no pointer.
@Test(arguments: [
  ("unsafe p.pointee", "unsafe"), ("unsafe (p.pointee)", "unsafe"),
  ("UnsafeRawPointer(bitPattern: 1)", "UnsafeRawPointer"),
  ("unsafeBitCast(1, to: Int.self)", "unsafeBitCast"),
])
func anUnsafeConstructIsRefusedInASite(expression: String, what: String) {
  #expect(
    literalRefusals(expression) == [
      "Page.swift:2: error: \(what): a page handles no pointer, and strict memory safety only asks that one be marked: use the safe API (an Array, a String's utf8, a Span), or exclude a file that must, as --exclude <path>=<reason> in typedhtml-lint.txt (TypedHTML's decision 56)"
    ])
}

/// Decision 56: the `@unsafe` attribute is refused as the marker is; the lexer reads it as one word.
@Test func theUnsafeAttributeIsRefusedInASite() {
  #expect(
    consumerLint("@unsafe func page() {}\n") == [
      "Page.swift:1: error: @unsafe: a page handles no pointer, and strict memory safety only asks that one be marked: use the safe API (an Array, a String's utf8, a Span), or exclude a file that must, as --exclude <path>=<reason> in typedhtml-lint.txt (TypedHTML's decision 56)"
    ])
}

/// A name `unsafe` is an identifier wherever Swift reads one, as the marker takes an expression after it on its line.
@Test(arguments: [
  "{ for unsafe in [\"x\"] { print(unsafe) } }", "{ let unsafe = 1; return unsafe + 1 }",
  "f(unsafe: 1)", "[unsafe, 2]", "x.unsafe", "unsafe(1)",
  "{ func g(unsafe flag: Bool, _ n: Int) {} }", #""\(unsafe) \(other)""#,
  #"{ if name == "\(unsafe)" {} }"#,
])
func aNameUnsafeIsNoMarker(expression: String) {
  #expect(literalRefusals(expression) == [])
}

/// A `dataset:` item htmx reads as an `Hx` attribute or event handler is refused at build time, with the library's text.
@Test(arguments: [
  (
    "Div(dataset: [DataAttribute(name: \"hx-post\", value: \"/x\")])",
    "Div's dataset gives data-hx-post, which htmx reads as hx-post: pass it as hx: Hx(…)"
  ),
  (
    "Div(dataset: [DataAttribute(name: \"hx-on-click\", value: \"go()\")])",
    "Div's dataset gives data-hx-on-click, which htmx reads as hx-on-click, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"click\", …)"
  ),
  (
    "Div(dataset: [DataAttribute(name: \"hx-vars\", value: \"a:1\")])",
    "Div's dataset gives data-hx-vars, which htmx reads as hx-vars, which htmx evaluates as script: pass it as hx: Hx(vals: …), or a value computed in the browser from a Script file, which listens for htmx:configRequest and sets event.detail.parameters"
  ),
  (
    "Circle(r: 1, dataset: [DataAttribute(name: \"hx-swap-oob\", value: \"true\")])",
    "Circle's dataset gives data-hx-swap-oob, which htmx reads as hx-swap-oob: pass it as attributes: [Attribute(name: \"hx-swap-oob\", value: …)]"
  ),
  (
    "Script(src: \"/x.js\", dataset: [DataAttribute(name: \"hx-preserve\", value: \"true\")])",
    "Script's dataset gives data-hx-preserve, which htmx reads as hx-preserve: pass it as attributes: [Attribute(name: \"hx-preserve\", value: …)]"
  ),
  (
    "Circle(r: 1, dataset: [DataAttribute(name: \"hx-get\", value: \"/x\")])",
    "Circle's dataset gives data-hx-get, which htmx reads as hx-get, but Circle takes no htmx attributes"
  ),
])
func aDatasetItemHtmxReadsIsRefused(expression: String, want: String) {
  #expect(literalRefusals(expression) == ["Page.swift:2: error: " + want])
}

/// Invalid literals for `LanguageTag`, `FormName`, `URLValue`, `Alt.text`, `HxTrigger(_:filter:)` and `HxTrigger.raw` are refused at build
/// time, at the literal's line and in the whole of the library's words.
@Test(
  arguments: [
    (
      "Document(lang: \"\", head: Head(title: \"x\"), body: Body(children: []))",
      languageTagRefusal("")
    ),
    ("Div(lang: \"en US\", children: [])", languageTagRefusal("en US")),
    ("Input(name: \"\")", formNameRefusal("")),
    ("Select(name: \"isindex\", options: [])", formNameRefusal("isindex")),
    ("Img(alt: .text(\"\"), src: \"/a.png\")", wordsRefusal("")),
    (
      "A(href: \"javascript:void(0)\", children: [\"x\"])",
      urlRefusal("javascript:void(0)")
    ),
    ("Use(href: \" JavaScript:x\")", urlRefusal(" JavaScript:x")),
    ("URLValue(\"java\\nscript:x\")", urlRefusal("java\nscript:x")),
    ("TypedHTML.URLValue(\"javascript:\")", urlRefusal("javascript:")),
    ("Hx(request: .post(\"javascript:x\"))", urlRefusal("javascript:x")),
    ("HxRequest.get(\"javascript:x\")", urlRefusal("javascript:x")),
    ("Hx(pushURL: .url(\"javascript:x\"))", urlRefusal("javascript:x")),
    ("Video(resource: .src(\"javascript:x\"))", urlRefusal("javascript:x")),
    (
      "Object(attributes: [Attribute(name: \"data\", value: \"javascript:x\")], children: [])",
      attributeRefusal("data", value: "javascript:x", element: "Object")
    ),
    (
      "TypedHTML.Attribute(name: \"ping\", value: \"/a javascript:x\")",
      // Written out, as no other row holds the words for an element that is not read.
      RefusalText(
        "an element's attributes give ping", .escaped("/a javascript:x"),
        ": a browser runs a javascript: address as script in the page: judge an address from data before giving it to the attribute, letting pass the schemes the page means (https:, http:, mailto:), and leave the attribute out otherwise; what a click runs goes in a Script file"
      )
    ),
    (
      "A(attributes: [Attribute(name: \"href\", value: \"javascript:x\")], children: [\"x\"])",
      attributeRefusal("href", value: "javascript:x", element: "A")
    ),
    (
      "Div(attributes: [Attribute(name: \"data-hx-replace-url\", value: \"javascript:x\")])",
      attributeRefusal("data-hx-replace-url", value: "javascript:x", element: "Div")
    ),
    (
      "Div(dataset: [DataAttribute(name: \"hx-replace-url\", value: \"javascript:x\")])",
      datasetRefusal("hx-replace-url", value: "javascript:x", element: "Div")
    ),
    ("Alt.text(\" \")", wordsRefusal(" ")),
    ("TypedHTML.Alt.text(\"\")", wordsRefusal("")),
    ("Hx(pushURL: .url(\"\"))", hxPushURLRefusal("")),
    ("HxPushURL.url(\"unset\")", hxPushURLRefusal("unset")),
    ("HxPushURL.url(\"javascript:x\")", urlRefusal("javascript:x")),
    (
      "HxSync(.closest(\"form:not(.busy)\"), strategy: .abort)",
      hxSyncSelectorRefusal("form:not(.busy)")
    ),
    (
      "Hx(params: .only([\"id\", \"a,b\"]))",
      hxParamRefusal("a,b", opensOnly: false, isAlone: false)
    ),
    ("Hx(params: .not([\"\"]))", hxParamRefusal("", opensOnly: false, isAlone: true)),
    ("Hx(params: .only([\"*\",]))", hxParamRefusal("*", opensOnly: true, isAlone: true)),
    ("HxParams.only([\"none\",])", hxParamRefusal("none", opensOnly: true, isAlone: true)),
    ("HxParams.only([\"unset\" , ])", hxParamRefusal("unset", opensOnly: true, isAlone: true)),
    ("URLValue(\"javascript:x\",)", urlRefusal("javascript:x")),
    ("Alt.text(\" \",)", wordsRefusal(" ")),
    ("HxSync(.closest(\"a:b\",))", hxSyncSelectorRefusal("a:b")),
    (
      "HxParams.only([\"not x\", \"id\"])", hxParamRefusal("not x", opensOnly: true, isAlone: false)
    ),
    ("HxTrigger(.input, filter: \"\")", hxTriggerFilterRefusal("")),
    ("HxTrigger(.input, filter: \"a]b\")", hxTriggerFilterRefusal("a]b")),
    ("HxTrigger(.input, filter: \"x/2\")", hxTriggerFilterRefusal("x/2")),
    ("HxTrigger.raw(\"\")", hxTriggerRawRefusal("")),
    ("TypedHTML.HxTrigger.raw(\"click[x/2]\")", hxTriggerRawRefusal("click[x/2]")),
    (
      "Hx(trigger: [HxTrigger(.click), .raw(\"click from:next\")])",
      hxTriggerRawRefusal("click from:next")
    ),
    ("HxTrigger.raw(\"click[ ]\")", hxTriggerRawRefusal("click[ ]")),
    ("HxTrigger.raw(\"every 36000m\")", hxTriggerRawRefusal("every 36000m")),
    ("HxTrigger.raw(\"input delay:0.4ms\")", hxTriggerRawRefusal("input delay:0.4ms")),
    ("HxTrigger(.input, filter: #\"a\\b]c\"#)", hxTriggerFilterRefusal("a\\b]c")),
    ("Head(title: \"\\t\")", wordsRefusal("\t")),
    ("Alt.text(\"\\u{200B}\")", wordsRefusal("\u{200B}")),
    ("Div(id: \"a\\\\ b\")", idRefusal("a\\ b")),
    ("Div(class: [\"a\\tb\"])", classRefusal("a\tb")),
  ] as [(String, RefusalText?)])
func anInvalidValueLiteralIsRefusedAtBuildTime(expression: String, want: RefusalText?) throws {
  let text = try #require(want, "the library takes the value itself").withValue
  #expect(literalRefusals(expression) == ["Page.swift:2: error: " + text])
}

/// `Form(name:)` and `Meta(name:)` take `String`, not `FormName`; valid tags, names and filters pass.
@Test(arguments: [
  "Form(name: \"\", children: [])",
  "Meta(name: \"isindex\", content: \"x\")",
  "Document(lang: \"zh-Hant-TW\", head: Head(title: \"x\"), body: Body(children: []))",
  "Input(name: \"email\")",
  "Img(alt: .text(\"Logo\"), src: \"/a.png\")",
  "HxTrigger(.input, filter: \"this.value!==''\")",
  "HxTrigger(.input, filter: \"keys[0]\")",
  "Hx(trigger: [.raw(\"intersect threshold:0.5\"), HxTrigger.raw(\"click[keys[0]]\")])",
  "Shelf(trigger: [.raw(\"\")])",
  "Hx(target: .css(\"a,b\"), include: [.id(\"a,b\"), .closest(\"form:hover,a\")])",
  "Shelf(params: .only([\"none\"]))",
  "Shelf(.closest(\"a:b\"))",
  "HxSync(.closest(\"form\"), strategy: .abort)",
  "HxSync(.id(\"cart:rows\"))",
  "HxSync(.closest(\"form,fieldset\"))",
  "Hx(params: .only([\"id\", \"none\"]))",
  "Hx(confirm: \"unset it?\", pushURL: .url(\"./true\"))",
  "Head(title: \"unset\")",
  "Hx(params: .not([\"none\"]))",
  "A(href: \"/javascript:\", children: [\"x\"])",
  "Img(alt: .decorative, src: \"data:image/gif;,x\")",
  "Hx(request: .get(\"/a\"), pushURL: .url(\"?u=javascript:x\"))",
  "Shelf(request: .get(\"javascript:x\"))",
  "Object(attributes: [Attribute(name: \"x-data\", value: \"javascript:x\")], children: [])",
  "Div(dataset: [DataAttribute(name: \"plan\", value: \"pro\")])",
  "KitCard(dataset: [DataAttribute(name: \"hx-post\", value: \"/x\")])",
])
func aValidValueLiteralOrStringNamePasses(expression: String) {
  #expect(literalRefusals(expression) == [])
}

/// A site's own `Alt` type is not read as TypedHTML's unless qualified.
@Test func aSitesOwnAltIsNotJudgedAsTypedHTMLs() {
  let source = "enum Alt { case text(String) }\nfunc f() { _ = Alt.text(\"\") }\n"
  #expect(consumerLint(source) == [])
}

/// Each init label whose value is an `ID`, a list of them, or another judged value is read from the library's inits
/// (`literalParameters`), so a literal there is refused whatever the label's name.
@Test(
  arguments: [
    ("Label(for: \"a b\", children: [])", idRefusal("a b")),
    ("Input(form: \"\", name: \"q\")", idRefusal("")),
    ("Input(list: \"a b\", name: \"q\")", idRefusal("a b")),
    ("Button(commandfor: \"a b\", children: [\"Open\"])", idRefusal("a b")),
    ("Button(popovertarget: \"\", children: [\"Open\"])", idRefusal("")),
    ("Output(for: [\"a\", \"b c\"], name: \"sum\", children: [])", idRefusal("b c")),
    ("ARIA(labelledby: [\"\"])", idRefusal("")),
    ("ARIA(label: \" \")", wordsRefusal(" ")),
  ] as [(String, RefusalText?)])
func aLiteralOfAJudgedValueIsRefusedAtAnyLabelTakingIt(expression: String, want: RefusalText?)
  throws
{
  let text = try #require(want, "the library takes the value itself").withValue
  #expect(literalRefusals(expression) == ["Page.swift:2: error: " + text])
}

/// A label whose overloads take values of several types (`KitRefusal(refusing:)`) is not judged.
@Test func aLabelOfOverloadsOfSeveralTypesIsNotJudged() {
  #expect(literalRefusals("KitRefusal(refusing: \"a b\")") == [])
}

/// A literal holding an escape Swift does not define (`\q`, `\u{}`) is not read: the compiler refuses it.
@Test(arguments: [#"Div(id: "a\q b", children: [])"#, #"Div(id: "\u{} b", children: [])"#])
func aLiteralWithAnUnknownEscapeIsNotRead(expression: String) {
  #expect(literalRefusals(expression) == [])
}

/// A refusal in a dependency's checkout names moving the dependency to a newer version, not the line to change.
@Test(arguments: [
  "/site/.build/checkouts/cider-ui/typedhtml-lint.txt:1: error: --unlinted X: delete this line",
  "/site/DerivedData/SourcePackages/checkouts/cider-ui/Package.swift:9: error: target X",
])
func aRefusalInADependencysCheckoutNamesItsVersion(finding: String) {
  #expect(
    inDependencyCheckout(finding)
      == finding
      + " (this file is in the checkout of the dependency cider-ui, which the build replaces: its version predates the rule, so move cider-ui to a version made for this TypedHTML)"
  )
}

@Test func aRefusalInTheSitesOwnFilesIsUnchanged() {
  let finding = "/site/Sources/checkouts/Page.swift:2: error: x"
  #expect(inDependencyCheckout(finding) == finding)
}

@Test func aConfigLineRefusedInADependencysCheckoutNamesItsVersion() {
  let error = LintUsageError.configLine(
    place: "/site/.build/checkouts/cider-ui/typedhtml-lint.txt:1", "delete this line")
  #expect(error.description.hasSuffix("so move cider-ui to a version made for this TypedHTML)"))
}

/// The generator reads every element's init: each takes `id:` and `class:` but `Raw` and `SVGTitle`, which take
/// neither, so a misread init cannot drop its literal checks unseen.
@Test func everyElementsIdAndClassAreInTheTableOfJudgedValues() {
  let missing = elementTypeNames.subtracting(["Raw", "SVGTitle"]).filter {
    literalParameters[$0]?["id"] != .id || literalParameters[$0]?["class"] != .classList
  }
  #expect(missing.isEmpty, "\(missing.sorted())")
}

/// A `!` that does not touch what stands before it is a prefix not (decision 53's doc comment on `forced`): after
/// `try`, in the interpolation after another one, and after the `unsafe` marker, which is refused alone.
@Test func aPrefixNotIsNoForceUnwrap() {
  #expect(literalRefusals("{ (g: () throws -> Bool) in try !g() }") == [])
  #expect(literalRefusals(#"["\(label): \(!hidden)", "\(name(1))\(!hidden)"]"#) == [])
  #expect(literalRefusals("unsafe !(p.pointee == 0)").map { $0.contains("unwrap") } == [false])
}

/// Swift reads `unsafe` before a leading-dot member or a prefix operator as the marker (swiftc
/// -strict-memory-safety takes `unsafe .init(bitPattern: 8)`, `unsafe -p.pointee` and `unsafe !(p.pointee == 0)`
/// as marked), so decision 56 refuses each.
@Test(arguments: ["unsafe .init(bitPattern: 8)", "unsafe -p.pointee", "unsafe !(p.pointee == 0)"])
func theUnsafeMarkerBeforeADotOrAPrefixOperatorIsRefused(expression: String) {
  #expect(literalRefusals(expression).contains { $0.contains("error: unsafe: ") })
}
