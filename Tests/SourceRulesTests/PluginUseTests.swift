import Foundation
import SourceRules
import Testing

// Decision 47.

private let lintPlugin = ".plugin(name: \"TypedHTMLLint\", package: \"typed-html\")"

/// What a target is `unread` with, at a line of the manifest.
private func told(_ line: Int, _ what: String) -> String {
  "unread(\"plugins: not followed at line \(line): \(what)\")"
}

private let changedOtherwise =
  "plugins is used other than as <t>.plugins = … in a loop over package.targets at the top level"
private let advice =
  "what is not followed is refused in no build: write it as a list, a let or a + to have it checked, or leave it"
private let choiceDiffers = "the ways of a choice differ"

private func read(_ manifest: String) -> [String] {
  manifestTargets(manifest).map {
    "\($0.name ?? "-"):\($0.line) \($0.lint.isApplied ? "applied" : "\($0.lint)")"
  }
}

@Test func eachTargetIsReadWithWhetherItAppliesThePlugin() {
  let text = """
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Kit"),
        .executableTarget(name: "Server", plugins: [\(lintPlugin)]),
        .testTarget(
          name: "SiteTests",
          plugins: [\(lintPlugin)]),
        .plugin(name: "Gen", capability: .buildTool()),
        .macro(name: "Macros"),
      ]
    )
    """
  #expect(read(text) == ["Kit:4 omitted", "Server:5 applied", "SiteTests:7 applied"])
}

/// SwiftPM knows a package taken from an address by the address's last part, in lower case, and refuses a `package:`
/// that names it otherwise. The version is no number, which would age, and a minor version may break a site, so the
/// line takes none past the one written.
@Test func readmesManifestNamesThePackageAsItsAddressDoes() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  let readme = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
  let address = "https://github.com/at-least/typed-html"
  let dependencies = readme.matches(of: /\.package\([^`].*/).map { String($0.output) }
  #expect(
    dependencies == [".package(url: \"\(address)\", .upToNextMinor(from: \"<newest tag>\"))"])
  let listings = readme.matches(of: /git ls-remote.*/).map { String($0.output) }
  #expect(
    listings == [
      "git ls-remote --tags --refs --sort=-version:refname \(address) 'refs/tags/[0-9]*'"
    ])
  let identity = try #require(address.split(separator: "/").last)
  let manifest = try #require(
    readme.split(separator: "```").first { $0.hasPrefix("swift\n// swift-tools-version") })
  let own = try String(contentsOf: root.appending(path: "Package.swift"), encoding: .utf8)
  let declared = own.matches(of: #/\.(library|plugin)\(name: "([^"]+)", targets: /#).map {
    ($0.output.1 == "library" ? "product" : "plugin", $0.output.2)
  }
  let allowed = declared.map { ".\($0)(name: \"\($1)\", package: \"\(identity)\")" }
  let taken = readme.matches(of: #/\.(product|plugin)\(name: .*?\)/#).map { String($0.output.0) }
  #expect(taken.count == 2)
  #expect(taken.allSatisfy(allowed.contains), "\(taken): Package.swift declares \(allowed)")
  #expect(readme.matches(of: /package: "/).count == taken.count, "a package: not read here")
  for line in try [#/swift-tools-version: .*/#, #/platforms: .*/#].map({
    try #require(own.firstMatch(of: $0))
  }) {
    #expect(manifest.contains(line.output), "README.md's manifest needs what this package does")
  }
  #expect(read(String(manifest)) == ["Site:13 applied"])
  #expect(warningsAsErrors(manifest: String(manifest), target: "Site") == .set)
}

/// A string's text is no bracket and no word of the manifest: neither ends or skips a target's arguments.
@Test(arguments: [")", "]", "{", ",", "#if", "for"])
func aStringSpelledAsAMarkIsReadAsNone(value: String) {
  let manifest = """
    let package = Package(
      name: "site",
      targets: [
        .target(
          name: "Site",
          swiftSettings: [.define("MARK", to: "\(value)"), .treatAllWarnings(as: .error)],
          plugins: [.plugin(name: "TypedHTMLLint", package: "typed-html")])
      ]
    )
    """
  #expect(manifestTargets(manifest).map(\.lint) == [.applied(package: "typed-html")])
  #expect(warningsAsErrors(manifest: manifest, target: "Site") == .set)
}

/// A quote with a combining mark after it is another Character than a quote, and is one all the same.
@Test func aNameThatBeginsWithACombiningMarkIsRead() {
  let manifest = """
    let package = Package(
      name: "site",
      targets: [
        .target(
          name: "\u{301}Site",
          plugins: [.plugin(name: "TypedHTMLLint", package: "\u{301}typed-html")]),
        .target(name: "Tool", plugins: [.plugin(name: "\u{301}Other", package: "other")]),
      ]
    )
    """
  #expect(manifestTargets(manifest).map(\.name) == ["\u{301}Site", "Tool"])
  #expect(
    manifestTargets(manifest).map(\.lint) == [.applied(package: "\u{301}typed-html"), .omitted])
}

/// A raw string names the target, the plugin and its package as a plain one does.
@Test func aRawStringInAManifestIsReadAsAPlainOne() {
  let manifest = ##"""
    let lint = #"TypedHTMLLint"#
    let package = Package(
      name: "site",
      targets: [
        .target(
          name: #"Site"#,
          swiftSettings: [.treatAllWarnings(as: .error)],
          plugins: [.plugin(name: lint, package: #"typed-html"#)])
      ]
    )
    """##
  #expect(manifestTargets(manifest).map(\.name) == ["Site"])
  #expect(manifestTargets(manifest).map(\.lint) == [.applied(package: "typed-html")])
  #expect(warningsAsErrors(manifest: manifest, target: "Site") == .set)
}

/// A constant `plugins:` names is read, and the constants it is built from.
@Test func aPluginsConstantIsRead() {
  let text = """
    let lint: [Target.PluginUsage] = [\(lintPlugin)]
    let all = lint + []
    let none: [Target.PluginUsage] = []
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Kit", plugins: lint),
        .target(name: "Site", plugins: all),
        .target(name: "Tool", plugins: none),
      ]
    )
    """
  #expect(read(text) == ["Kit:7 applied", "Site:8 applied", "Tool:9 omitted"])
}

/// A constant named through its type is read as one; the member after it is no implicit member.
@Test func aConstantNamedThroughItsTypeIsRead() {
  let text = """
    enum Plugins { static let lint: [Target.PluginUsage] = [\(lintPlugin)] }
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Site", plugins: Plugins.lint),
      ]
    )
    """
  #expect(read(text) == ["Site:5 applied"])
}

@Test(arguments: [
  "#if os(macOS)\nfor target in package.targets {\n  target.plugins = [\(lintPlugin)]\n}\n#endif",
  "for target in package.targets {\n  #if os(macOS)\n  target.plugins = [\(lintPlugin)]\n  #endif\n}",
])
func aPluginLoopUnderIfDoesNotApplyThePlugin(loop: String) {
  let text = """
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Site"),
      ]
    )
    \(loop)
    """
  #expect(manifestTargets(text).map(\.lint.isApplied) == [false])
}

/// A loop's assignment is what the target has: it takes away the plugin the target gave itself, or may.
@Test(arguments: [
  ("for target in package.targets { target.plugins = [OTHER] }", "omitted"),
  (
    "for target in package.targets { target.plugins = local ? [LINT] : [] }", told(2, choiceDiffers)
  ),
  ("for target in package.targets { target.plugins = more() }", told(2, "what more() gives")),
  ("for target in package.targets { if local { target.plugins = [] } }", told(2, changedOtherwise)),
  (
    "for target in package.targets where target.name.hasPrefix(\"S\") { target.plugins = [] }",
    told(2, changedOtherwise)
  ),
  ("package.targets.forEach { $0.plugins?.removeAll() }", told(2, changedOtherwise)),
  ("for target in package.targets where target.name == \"Kit\" { target.plugins = [] }", "applied"),
  (
    "for target in package.targets { target.plugins = (target.plugins ?? []) + [OTHER] }", "applied"
  ),
  ("for target in package.targets { target.plugins = target.plugins ?? [] }", "applied"),
  ("for target in package.targets { target.plugins?.append(OTHER) }", told(2, changedOtherwise)),
])
func aLoopThatMayTakeThePluginAwayIsRead(loop: String, lint: String) {
  let text = """
    let package = Package(name: "site", targets: [.target(name: "Site", plugins: [LINT])])
    \(loop)
    """.replacingOccurrences(of: "LINT", with: lintPlugin)
    .replacingOccurrences(of: "OTHER", with: ".plugin(name: \"Other\", package: \"other\")")
  #expect(read(text) == ["Site:1 \(lint)"])
}

/// Only the target's own arguments count: not a dependency's or a product's `name:`, nor a nested list's.
@Test func aNameInsideNestedBracketsIsNotTheTargets() {
  let text = """
    let package = Package(
      name: "site",
      targets: [
        .target(
          name: "Site",
          dependencies: [.target(name: "Kit"), .product(name: "TypedHTML", package: "typed-html")],
          swiftSettings: [.define("X", .when(platforms: [.linux]))]),
        .target(name: "Kit"),
      ]
    )
    """
  #expect(read(text) == ["Site:5 omitted", "Kit:8 omitted"])
}

/// Another plugin is not TypedHTMLLint, though its `package:` label is a name the manifest declares, and another
/// target applies it.
@Test func aTargetApplyingAnotherPluginOmitsIt() {
  let text = """
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Site", plugins: [\(lintPlugin)]),
        .target(name: "Gen", plugins: [.plugin(name: "Other", package: "other")]),
      ]
    )
    """
  #expect(read(text) == ["Site:4 applied", "Gen:5 omitted"])
}

/// What the reader cannot follow it lets pass (decision 36), saying why: `plugins:` a function builds, a target whose
/// name a function gives, and one declared under `#if`, which may not be built.
@Test func whatTheReaderCannotFollowIsUnread() {
  let text = """
    var package = Package(
      name: "site",
      targets: [
        .target(name: "Site", plugins: lintPlugins()),
        .target(name: siteName()),
      ]
    )
    #if os(Linux)
      package.targets.append(.target(name: "Linux"))
    #endif
    """
  #expect(
    read(text) == [
      "Site:4 " + told(4, "what lintPlugins() gives"),
      #"-:5 unread("its name: is no literal the reader follows")"#,
      "Linux:9 " + told(9, "the target is declared under #if"),
    ])
}

/// A target's name and the plugin's given through a constant are read where they stand, of two on one line too.
@Test func aNameGivenThroughAConstantIsRead() {
  let text = """
    let siteName = "Site"; let lintName = "TypedHTMLLint"
    let package = Package(
      name: "site",
      targets: [
        .target(name: siteName, plugins: [.plugin(name: lintName, package: "typed-html")]),
        .target(name: "Gen", plugins: [.plugin(name: pluginName(), package: "typed-html")]),
      ]
    )
    """
  #expect(
    read(text) == [
      "Site:5 applied",
      "Gen:6 "
        + told(6, "what .plugin(name: pluginName(), package: \\\"typed-html\\\") gives"),
    ])
}

/// A target applies the plugin only where every way its `plugins:` can fall gives it. One that may be left without it is
/// told as not judged, and one that no way gives it is refused.
@Test(arguments: [
  ("local ? [LINT] : []", told(8, choiceDiffers)),
  ("local ? [] : [LINT]", told(8, choiceDiffers)),
  ("[OTHER] + (local ? [LINT] : [])", told(8, choiceDiffers)),
  ("[local ? LINT : OTHER]", told(8, choiceDiffers)),
  ("chosen", told(2, choiceDiffers)),
  (
    "[LINT].filter { _ in local }",
    told(
      8, "what [.plugin(name: \\\"TypedHTMLLint\\\", package: \\\"typed-html\\\")].filter {… gives")
  ),
  (
    "{ [LINT] }()",
    told(8, "what { [.plugin(name: \\\"TypedHTMLLint\\\", package: \\\"typed-html\\\")] }(… gives")
  ),
  (
    "only([LINT], where: local)",
    told(8, "what only([.plugin(name: \\\"TypedHTMLLint\\\", package: \\\"typed-html\\\")],… gives")
  ),
  ("if local { [LINT] } else { [] }", told(8, choiceDiffers)),
  ("local ? more() : []", told(8, "what more() gives")),
  ("[OTHER] + more()", told(8, "what more() gives")),
  ("Plugins.computed", told(3, "computed is a var that is computed, or given its value later")),
  ("local ? [LINT] : [OTHER, LINT]", "applied"),
  ("local ? [LINT] : ci ? [LINT] : [LINT, OTHER]", "applied"),
  ("[local ? OTHER : LINT, LINT]", "applied"),
  ("[LINT] + more()", "applied"),
  ("([OTHER] + [LINT]) as [Target.PluginUsage]", "applied"),
  ("[Target.PluginUsage.plugin(name: \"TypedHTMLLint\", package: \"typed-html\")]", "applied"),
  ("local ? [] : [OTHER]", "omitted"),
  ("nil", "omitted"),
])
func aTargetAppliesThePluginWhereEachWayItsListCanFallGivesIt(plugins: String, lint: String) {
  let text = """
    let local = Context.environment["CI"] == nil
    let chosen: [Target.PluginUsage] = local ? [LINT] : []
    enum Plugins { static var computed: [Target.PluginUsage] { more() } }
    let other = [LINT]
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Site", plugins: \(plugins)),
      ]
    )
    """.replacingOccurrences(of: "LINT", with: lintPlugin)
    .replacingOccurrences(of: "OTHER", with: ".plugin(name: \"Other\", package: \"other\")")
  #expect(read(text) == ["Site:8 \(lint)"])
}

/// A constant given a value at several places is not followed, though each of them gives the plugin.
@Test(arguments: [
  (
    "#if os(macOS)\nlet lint = [LINT]\n#else\nlet lint = []\n#endif",
    told(2, "lint is declared more than once")
  ),
  ("var lint = [LINT]\nif local {\n  lint = []\n}\n", told(1, "lint is a var, which may change")),
  ("var lint = []\nif local {\n  lint += [LINT]\n}\n", told(1, "lint is a var, which may change")),
  (
    "let lint: [Target.PluginUsage]\nif local {\n  lint = [LINT]\n} else { lint = [] }",
    told(1, "lint is declared without a value")
  ),
  (
    "#if os(macOS)\nlet lint = [LINT]\n#else\nlet lint = [LINT]\n#endif",
    told(2, "lint is declared more than once")
  ),
  ("var lint = [LINT]\nlint += [more()]\n\n", told(1, "lint is a var, which may change")),
])
func aPluginsConstantOfSeveralValuesIsNotFollowed(constant: String, lint: String) {
  let text = """
    \(constant)
    let package = Package(name: "site", targets: [.target(name: "Site", plugins: lint)])
    """.replacingOccurrences(of: "LINT", with: lintPlugin)
  #expect(read(text).map { $0.drop { $0 != " " }.dropFirst() } == [lint[...]])
}

/// A target whose name is not read is told whether it applies the plugin or not: no `--uses-typedhtml` and no line of
/// `typedhtml-lint.txt` finds it by name.
@Test(arguments: [
  "\"Si\" + \"te\"", "\"\\(prefix)te\"", "local ? \"Site\" : \"Page\"", "changed", "computed",
  "names()",
])
func aNameTheReaderCannotFollowIsUnreadThoughThePluginIsApplied(name: String) {
  let text = """
    var changed = "Old"; if local { changed = "Site" }
    var computed: String { "Site" }
    let after = "After"
    let package = Package(name: "site", targets: [.target(name: \(name), plugins: [\(lintPlugin)])])
    """
  #expect(read(text) == [#"-:4 unread("its name: is no literal the reader follows")"#])
}

/// A `.target(` that is a `Target.Dependency` is no target of the package, wherever the manifest writes it.
@Test(arguments: [
  ("let kits: [Target.Dependency] = [.target(name: \"Kit\")]", "kits", ""),
  ("var kits: [Target.Dependency] = []; kits += [.target(name: \"Kit\")]", "kits", ""),
  ("let kit = Target.Dependency.target(name: \"Kit\")", "[kit]", ""),
  ("func kits() -> [Target.Dependency] { [.target(name: \"Kit\")] }", "kits()", ""),
  ("", "base + [.target(name: \"Kit\")]", ""),
  ("", "local ? [.target(name: \"Kit\")] : []", ""),
  ("", "[\"Kit\"].map { .target(name: $0) }", ""),
  ("", "only(.target(name: \"Kit\", condition: .when(platforms: [.linux])))", ""),
  (
    "", "[]", "for target in package.targets { target.dependencies.append(.target(name: \"Kit\")) }"
  ),
  ("", "[]", "for target in package.targets { target.dependencies += [.target(name: \"Kit\")] }"),
])
func aTargetDependencyIsNoTarget(before: String, dependencies: String, after: String) {
  let text = """
    \(before)
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Site", dependencies: \(dependencies), plugins: [\(lintPlugin)]),
        .target(name: "Kit", plugins: [\(lintPlugin)]),
      ]
    )
    \(after)
    package.targets.append(.target(name: "Last"))
    """
  #expect(read(text) == ["Site:5 applied", "Kit:6 applied", "Last:10 omitted"])
}

@Test func aLoopOverEveryTargetAppliesIt() {
  let text = """
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Kit"),
      ]
    )
    for target in package.targets {
      target.plugins = (target.plugins ?? []) + [\(lintPlugin)]
    }
    """
  #expect(read(text) == ["Kit:4 applied"])
}

/// A `where` comparing the loop's target's `type` or `name` with `==` or `!=`, joined by `&&`, is read for each target.
@Test func aLoopWhereClauseIsReadForEachTarget() {
  let text = """
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Kit"),
        .executableTarget(name: "Tool"),
        .testTarget(name: "KitTests"),
      ]
    )
    for target in package.targets where target.type != .test && target.name != "Tool" {
      target.plugins = (target.plugins ?? []) + [\(lintPlugin)]
    }
    """
  #expect(read(text) == ["Kit:4 applied", "Tool:5 omitted", "KitTests:6 omitted"])
}

/// A loop that gives another plugin gives no target this one; one that may leave the target out is not followed,
/// whatever it gives.
@Test func aLoopGivingAnotherPluginLeavesTargetsOmitted() {
  let text = """
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Kit"),
      ]
    )
    for target in package.targets where target.name != "Tool" {
      target.plugins = [.plugin(name: "Other", package: "other")]
    }
    """
  #expect(read(text) == ["Kit:4 omitted"])
  #expect(
    read(text.replacing("target.name != \"Tool\"", with: "target.name.hasPrefix(\"K\")"))
      == ["Kit:4 " + told(8, changedOtherwise)])
}

/// A loop over package.targets giving the plugin that the reader cannot follow makes each target it may reach unread,
/// not omitted: a `where` of another shape, a condition in its body, a change other than an assignment, a closure
/// choosing the targets, a change not through the loop's variable, and `forEach`.
@Test(arguments: [
  "for target in package.targets where target.name.hasPrefix(\"K\") {\n  target.plugins = [\(lintPlugin)]\n}",
  "for target in package.targets {\n  if target.name == \"Kit\" { target.plugins = [\(lintPlugin)] }\n}",
  "for target in package.targets {\n  guard target.type != .test else { continue }\n  target.plugins = [\(lintPlugin)]\n}",
  "for target in package.targets {\n  target.plugins?.append(\(lintPlugin))\n}",
  "for target in package.targets.filter({ $0.type != .test }) {\n  target.plugins = [\(lintPlugin)]\n}",
  "for target in package.targets.filter { $0.type != .test } {\n  target.plugins = [\(lintPlugin)]\n}",
  "for index in package.targets.indices {\n  package.targets[index].plugins = [\(lintPlugin)]\n}",
  "package.targets.forEach {\n  $0.plugins = [\(lintPlugin)]\n}",
])
func aLoopTheReaderCannotFollowLeavesTargetsUnread(loop: String) {
  let text = """
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Kit"),
      ]
    )
    \(loop)
    """
  let line = loop.contains("else {") ? 9 : 8
  #expect(read(text) == ["Kit:4 " + told(line, changedOtherwise)])
}
private let manifest = """
  let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
  let lint: [Target.PluginUsage] = [\(lintPlugin)]
  let package = Package(
    name: "site",
    targets: [
      .target(name: "Kit"),
      .executableTarget(name: "Tool"),
      .target(name: "Site", swiftSettings: strict, plugins: lint),
      .testTarget(name: "SiteTests", swiftSettings: strict, plugins: lint),
      .binaryTarget(name: "Bin", path: "Bin.xcframework"),
    ]
  )
  """

/// `using` nil: every target the manifest names reaches TypedHTML.
private func run(
  _ target: String, config: String = "", manifest: String = manifest, using: Set<String>? = nil
) throws -> LintResult {
  let targets = manifestTargets(manifest)
  let parsed = try LintConfig(
    config, file: "/p/typedhtml-lint.txt", pathKind: { _ in .file }, targets: targets,
    usingTypedHTML: using ?? [])
  return lint(
    [(path: "/p/Sources/\(target)/Page.swift", text: "func page() {}\n")], partSources: [],
    printsCounts: false,
    target: LintTarget(
      name: target, manifest: (path: "/p/Package.swift", text: manifest), config: parsed,
      usingTypedHTML: using ?? Set(targets.compactMap(\.name))))
}

/// Decision 59: a target whose dependencies do not reach TypedHTML builds no page, so it needs no line.
@Test func aTargetNotReachingTypedHTMLIsNotJudged() throws {
  #expect(
    try run("Site", using: ["Site", "SiteTests", "Kit"]).findings == [refusal("Kit", line: 6)])
}

/// Decision 59: a line for such a target is refused, so a target that comes to depend on TypedHTML has none and is
/// judged.
@Test func anUnlintedLineForATargetNotReachingTypedHTMLIsRefused() throws {
  let result = try run(
    "Site", config: "--unlinted Kit: reads files\n--unlinted Tool: writes no page\n",
    using: ["Site", "SiteTests", "Kit"])
  #expect(
    result.findings == [
      "/p/typedhtml-lint.txt:2: error: --unlinted Tool: Tool's dependencies do not reach TypedHTML, so it builds no page and is not judged; delete this line"
    ])
}

private func refusal(_ target: String, line: Int, package: String = "typed-html") -> String {
  "/p/Package.swift:\(line): error: target \(target) builds without the TypedHTMLLint plugin: add .plugin(name: \"TypedHTMLLint\", package: \"\(package)\") to its plugins:, or name it in typedhtml-lint.txt as --unlinted \(target): <why it builds no page>"
}

/// A site whose target Tool applies no plugin and whose Site, at line 8, is given `plugins`.
private func site(before: String = "", plugins: String, after: String = "") -> String {
  """
  let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
  \(before)
  let package = Package(
    name: "site",
    targets: [
      .testTarget(name: "SiteTests", plugins: [.plugin(name: "TypedHTMLLint", package: tests())]),
      .executableTarget(name: "Tool"),
      .target(name: "Site", swiftSettings: strict\(plugins)),
    ]
  )
  \(after)
  """
}

/// The word SwiftPM knows the package by is the manifest's: the end of the address it is taken from, or the `name:` the
/// manifest gives the dependency. So the line to add has the word the plugin of the target that judges is given.
@Test(arguments: [
  (
    site(plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: \"typed-html\")]"),
    "typed-html"
  ),
  (
    site(plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: \"TypedHTML\")]"),
    "TypedHTML"
  ),
  (
    site(
      plugins:
        ", plugins: [.plugin(name: \"CiderLint\", package: \"cider-ui\"), .plugin(name: \"TypedHTMLLint\", package: \"typed-html\",)]"
    ), "typed-html"
  ),
  (
    site(
      before: "let library = \"typed-html\"",
      plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: library)]"), "typed-html"
  ),
  (
    site(
      before:
        "let library = \"typed-html\"; let lint: [Target.PluginUsage] = [.plugin(name: \"TypedHTMLLint\", package: library)]",
      plugins: ", plugins: lint"), "typed-html"
  ),
  (
    site(
      plugins: "",
      after:
        "for target in package.targets where target.name == \"Site\" {\n  target.plugins = [.plugin(name: \"TypedHTMLLint\", package: \"typed-html\")]\n}"
    ), "typed-html"
  ),
  // Another constant of the same loop, or of the same list, has two values or a property's name: the package has one word.
  (
    site(
      before:
        "let plugins: [Target.PluginUsage] = [.plugin(name: \"TypedHTMLLint\", package: \"typed-html\")]",
      plugins: "",
      after:
        "for target in package.targets where target.name == \"Site\" { target.plugins = plugins }"),
    "typed-html"
  ),
  (
    site(
      before: "let swiftSettings: [SwiftSetting] = [.treatAllWarnings(as: .error)]", plugins: "",
      after:
        "for target in package.targets where target.name == \"Site\" {\n  target.swiftSettings = swiftSettings\n  target.plugins = [.plugin(name: \"TypedHTMLLint\", package: \"typed-html\")]\n}"
    ), "typed-html"
  ),
  (
    site(
      before:
        "let plugins: [Target.PluginUsage] = [.plugin(name: \"TypedHTMLLint\", package: \"typed-html\")] + [.plugin(name: \"CiderLint\", package: \"cider-ui\")]",
      plugins: ", plugins: plugins"), "typed-html"
  ),
  (
    site(
      before: "let path = \"typed-html\"", plugins: "",
      after:
        "for target in package.targets where target.name == \"Site\" {\n  target.path = \"Site\"\n  target.plugins = [.plugin(name: \"TypedHTMLLint\", package: path)]\n}"
    ), "typed-html"
  ),
])
func theRefusalOfATargetWithoutThePluginNamesThePackageAsTheManifestDoes(
  manifest: String, package: String
) throws {
  #expect(
    try run("Site", manifest: manifest).findings == [refusal("Tool", line: 7, package: package)])
}

/// No word is guessed where the reader does not follow the one the manifest gives, or finds two: the refusal says whose
/// it is.
@Test(arguments: [
  site(
    plugins:
      ", plugins: [local ? .plugin(name: \"TypedHTMLLint\", package: \"TypedHTML\") : .plugin(name: \"TypedHTMLLint\", package: \"typed-html\")]"
  ),
  site(
    before: "var library = \"TypedHTML\"; if !local { library = \"typed-html\" }",
    plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: library)]"),
  site(
    plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: library)]",
    after:
      "#if os(Linux)\nlet library = \"TypedHTML\"\n#else\nlet library = \"typed-html\"\n#endif"),
  site(plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: library())]"),
  site(
    before: "var library = \"typed\"; library += \"-html\"",
    plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: library)]"),
  site(
    before:
      "var library = \"TypedHTML\"; if !local { library = \"typed-html\" }; let taken = library",
    plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: taken)]"),
  site(
    before: "let library = \"typed\"",
    plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: \"\\(library)-html\")]"),
  site(plugins: ", plugins: [.plugin(name: \"TypedHTMLLint\", package: \"typed\" + \"-html\")]"),
  site(
    plugins: "",
    after:
      "for target in package.targets where target.name == \"Site\" {\n  target.plugins = [.plugin(name: \"TypedHTMLLint\", package: library())]\n}"
  ),
])
func theRefusalOfATargetWithoutThePluginSaysWhosePackageItCouldNotRead(manifest: String) throws {
  #expect(
    try run("Site", manifest: manifest).findings == [
      "/p/Package.swift:7: error: target Tool builds without the TypedHTMLLint plugin: add that plugin to its plugins: as the manifest gives it to target Site (/p/Package.swift:8), .plugin(name: \"TypedHTMLLint\", package: …) with the same package:, which this lint does not read as one name (look in Site's plugins:, in a constant it names, or in a loop over package.targets); or name Tool in typedhtml-lint.txt as --unlinted Tool: <why it builds no page>"
    ])
}

/// The first target applying the plugin refuses each that does not, so a build prints each refusal once.
@Test func theFirstTargetApplyingThePluginRefusesEachTargetWithout() throws {
  #expect(try run("Site").findings == [refusal("Kit", line: 6), refusal("Tool", line: 7)])
  #expect(try run("SiteTests").findings == [])
}

/// A test target's run is not part of a plain `swift build`: a target that is no test target reports, when one applies
/// the plugin.
@Test func theFirstNonTestTargetApplyingThePluginReports() throws {
  let text = """
    let lint: [Target.PluginUsage] = [\(lintPlugin)]; let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
    let package = Package(
      name: "site",
      targets: [
        .testTarget(name: "SiteTests", swiftSettings: strict, plugins: lint),
        .target(name: "Kit"),
        .target(name: "Site", swiftSettings: strict, plugins: lint),
      ]
    )
    """
  #expect(try run("SiteTests", manifest: text).findings == [])
  #expect(try run("Site", manifest: text).findings == [refusal("Kit", line: 6)])
  let testsOnly = text.replacingOccurrences(
    of: #"name: "Site", swiftSettings: strict, plugins: lint"#, with: #"name: "Site""#)
  #expect(
    try run("SiteTests", manifest: testsOnly).findings == [
      refusal("Kit", line: 6), refusal("Site", line: 7),
    ])
}

/// The reporting run's summary names each target it could not judge and why, so a pass is told from a skip; an unread
/// target named --unlinted is listed as unlinted.
@Test func theSummaryNamesEachTargetNotJudged() throws {
  let text = """
    let lint: [Target.PluginUsage] = [\(lintPlugin)]; let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
    var package = Package(
      name: "site",
      targets: [
        .target(name: "Site", swiftSettings: strict, plugins: lint),
        .target(name: "Gen", plugins: lintPlugins()),
        .target(name: toolName()),
        .target(name: "Data", plugins: dataPlugins()),
      ]
    )
    #if os(Linux)
      package.targets.append(.target(name: "Linux"))
    #endif
    """
  let site = try run("Site", config: "--unlinted Data: holds files\n", manifest: text)
  #expect(site.findings == [])
  #expect(
    site.output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; 1 targets judged for the plugin (Site); 1 unlinted (Data: holds files); 2 targets not judged (Gen: plugins: not followed at line 6: what lintPlugins() gives; Linux: plugins: not followed at line 12: the target is declared under #if); target Site builds with warnings as errors; \(advice)"
    ])
}

private let inDoubt =
  ", where this build has that target, as SwiftPM does not name it as reaching TypedHTML; "

/// The run that judges names each target it found to apply the plugin, itself with them; each other run names that run;
/// and one given no --uses-typedhtml, whichever target it is of, says that it judges no other. `targets` is the manifest's list, with
/// SITE for Site with its settings, TESTS for the test target and LINT for the plugin of each.
@Test(
  arguments: [
    (
      "Site", ["Site", "SiteTests"], "[SITE, TESTS]",
      "2 targets judged for the plugin (Site, SiteTests); "
    ),
    ("Site", ["Site"], "[SITE, TESTS]", "1 targets judged for the plugin (Site); "),
    (
      "SiteTests", ["Site", "SiteTests"], "[SITE, TESTS]",
      "targets judged for the plugin by the run of target Site; "
    ),
    // SwiftPM does not have Site in this build.
    ("SiteTests", ["SiteTests"], "[SITE, TESTS]", "1 targets judged for the plugin (SiteTests); "),
    ("Site", [], "[SITE, TESTS]", "no other target judged for the plugin: no --uses-typedhtml; "),
    (
      "SiteTests", [], "[SITE, TESTS]",
      "no other target judged for the plugin: no --uses-typedhtml; "
    ),
    // Only the test target is read as applying it.
    (
      "Site", ["Site", "SiteTests"], "[UNREAD, TESTS]",
      "targets judged for the plugin by the run of test target SiteTests, which a plain swift build does not run; "
    ),
    // The one that applies it, Extra or SiteTests, is none that SwiftPM names: it may be in this build and it may not.
    (
      "Site", ["Site"], "[UNREAD] + (ci ? [.target(name: \"Extra\", plugins: LINT)] : [])",
      "targets judged for the plugin by the run of target Extra\(inDoubt)1 targets not judged (Site: \(unread)); ADVICE"
    ),
    (
      "Site", ["Site", "Page"], "[UNREAD, .target(name: \"Page\"), TESTS]",
      "targets judged for the plugin by the run of test target SiteTests, which a plain swift build does not run\(inDoubt)2 targets not judged (Site: \(unread); Page: without the TypedHTMLLint plugin, which the run of target SiteTests alone refuses); ADVICE"
    ),
  ] as [(String, [String], String, String)])
func theSummarySaysWhichTargetsWereJudgedOrWhichRunJudgesThem(
  target: String, using: [String], targets: String, said: String
) throws {
  let strict = "swiftSettings: [.treatAllWarnings(as: .error)]"
  let result = try run(
    target,
    manifest: "let package = Package(name: \"site\", targets: \(targets))"
      .replacing("SITE", with: ".target(name: \"Site\", \(strict), plugins: LINT)")
      .replacing("UNREAD", with: ".target(name: \"Site\", \(strict), plugins: lint())")
      .replacing("TESTS", with: ".testTarget(name: \"SiteTests\", \(strict), plugins: LINT)")
      .replacing("LINT", with: "[\(lintPlugin)]"),
    using: Set(using))
  #expect(result.findings == [])
  let settings = "target \(target) builds with warnings as errors"
  let rest =
    said.hasSuffix("ADVICE")
    ? said.replacing("ADVICE", with: "\(settings); \(advice)") : said + settings
  #expect(result.output == ["typedhtml-lint: 1 files, largest body none, limit 100; \(rest)"])
}

private let unread = "plugins: not followed at line 1: what lint() gives"

/// A target that applies the plugin and builds no page is in the build and none of those that SwiftPM names as reaching
/// TypedHTML: its run refuses the others, so the runs of the others say whose it is.
@Test func aTargetThatBuildsNoPageRefusesTheTargetsWithoutThePlugin() throws {
  let text =
    "let package = Package(name: \"site\", targets: [.target(name: \"Extra\", swiftSettings: [.treatAllWarnings(as: .error)], plugins: [\(lintPlugin)]), .target(name: \"Page\")])"
  #expect(try run("Extra", manifest: text, using: ["Page"]).findings == [refusal("Page", line: 1)])
}

private let strictSite =
  ".target(name: \"Site\", swiftSettings: [.treatAllWarnings(as: .error)], plugins: PLUGINS)"

/// The passing summary of a run for Site, whose manifest gives its targets as `targets`, without its first and its last
/// part, which are the same in each; or the first refusal of one that does not pass.
private func notJudged(
  _ targets: String, plugins: String = "[\(lintPlugin)]", config: String = "", using: Set<String>
) throws -> String {
  let result = try run(
    "Site", config: config,
    manifest: "let package = Package(name: \"site\", targets: \(targets))"
      .replacingOccurrences(of: "SITE", with: strictSite)
      .replacingOccurrences(of: "PLUGINS", with: plugins), using: using)
  if let refusal = result.findings.first { return refusal }
  return try #require(result.output.last).split(separator: "limit 100; ")[1]
    .replacingOccurrences(of: "target Site builds with warnings as errors", with: "")
    .replacingOccurrences(of: "; \(advice)", with: "ADVICE")
}

/// Each target that SwiftPM says reaches TypedHTML is judged or told: one that no call has the name of too.
@Test(arguments: [
  (
    "[SITE, .target(name: \"Pa\" + \"ge\", plugins: PLUGINS)]", "",
    "1 targets judged for the plugin (Site); 1 targets not judged (Page: the reader does not follow where the manifest declares it; a name: it does not follow is at line 1); ADVICE"
  ),
  (
    "[SITE, .target(name: \"Pa\" + \"ge\")]", "--unlinted Page: writes text\n",
    "1 targets judged for the plugin (Site); 1 unlinted (Page: writes text); "
  ),
  (
    "[SITE, .init(name: \"Page\")]", "",
    "1 targets judged for the plugin (Site); 1 targets not judged (Page: the reader does not follow where the manifest declares it); ADVICE"
  ),
  (
    "[SITE, .target(name: \"Page\", plugins: local ? PLUGINS : [])]", "",
    "1 targets judged for the plugin (Site); 1 targets not judged (Page: plugins: not followed at line 1: the ways of a choice differ); ADVICE"
  ),
  // Targets of one reason are named together.
  (
    "[SITE, .target(name: \"Page\", plugins: lint()), .target(name: \"Tool\", plugins: lint())]",
    "",
    "1 targets judged for the plugin (Site); 2 targets not judged (Page, Tool: plugins: not followed at line 1: what lint() gives); ADVICE"
  ),
  // It may be a dependency's, or the target's that a loop then gives what it depends on.
  (
    "pages + [SITE]); let pages: [Target] = [.target(name: \"Page\")", "",
    "1 targets judged for the plugin (Site); 1 targets not judged (Page: .target(name: \"Page\") at line 1, which gives nothing but a name, may be a dependency); ADVICE"
  ),
])
func theSummaryNamesEachTargetReachingTypedHTMLThatTheReaderDoesNotFollow(
  targets: String, config: String, said: String
) throws {
  #expect(
    try notJudged(
      targets, config: config,
      using: targets.contains("Tool") ? ["Site", "Page", "Tool"] : ["Site", "Page"]) == said)
}

/// Where no target is read as applying the plugin no run refuses the others, and each says so.
@Test func aRunSaysThatNoTargetIsReadAsApplyingThePlugin() throws {
  #expect(
    try notJudged(
      "[SITE, .target(name: \"Page\"), .target(name: \"Tool\")]", plugins: "lint()",
      using: ["Site", "Page"])
      == "2 targets not judged (Site: plugins: not followed at line 1: what lint() gives; Page: without the TypedHTMLLint plugin, and no run refuses that, as the reader finds TypedHTMLLint for sure on no target); ADVICE"
  )
}

/// A run for each target that SwiftPM builds refuses nothing of a kit's plugin either where none of them is the one that
/// judges, and tells it.
@Test func aRunRefusesNoKitsPluginWhereNoTargetIsReadAsApplyingThePlugin() throws {
  let text =
    "let package = Package(name: \"site\", targets: [.target(name: \"Site\", swiftSettings: [.treatAllWarnings(as: .error)], plugins: lint()), .target(name: \"Page\")])"
  let result = lint(
    [(path: "/p/Sources/Site/Page.swift", text: "func page() {}\n")], partSources: [],
    printsCounts: false,
    target: LintTarget(
      name: "Site", manifest: (path: "/p/Package.swift", text: text), config: .empty,
      usingTypedHTML: ["Site", "Page"],
      kitPlugins: ["Site", "Page"].map {
        LintTarget.KitPlugin(target: $0, package: "cider-ui", plugin: "CiderLint")
      }))
  #expect(result.findings == [])
  #expect(
    result.output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; 4 targets not judged (Site, Site for CiderLint: plugins: not followed at line 1: what lint() gives; Page: without the TypedHTMLLint plugin, and no run refuses that, as the reader finds TypedHTMLLint for sure on no target; Page for CiderLint: without the CiderLint plugin, and no run refuses that, as the reader finds TypedHTMLLint for sure on no target); target Site builds with warnings as errors; \(advice)"
    ])
}

/// The run that judges is one that SwiftPM has, a test target's too: a target declared for some builds alone has none in
/// the others, which would then judge nothing.
@Test func aTargetThatThisBuildIsWithoutJudgesNone() throws {
  let text =
    "let package = Package(name: \"site\", targets: [.testTarget(name: \"SiteTests\", swiftSettings: [.treatAllWarnings(as: .error)], plugins: [\(lintPlugin)]), .target(name: \"Page\")] + (ci ? [.target(name: \"Extra\", plugins: [\(lintPlugin)])] : []) + [])"
  #expect(
    try run("SiteTests", manifest: text, using: ["SiteTests", "Page"]).findings == [
      refusal("Page", line: 1)
    ])
  #expect(
    try notJudged(
      "ci ? [.target(name: \"Extra\", plugins: PLUGINS)] : [SITE, .target(name: \"Page\", dependencies: [])]",
      plugins: "[\(lintPlugin)]", using: ["Site", "Page"]) == refusal("Page", line: 1))
}

/// A run by hand is told of no target that reaches TypedHTML, and passes over each it reads.
@Test func aRunToldOfNoTargetReachingTypedHTMLSaysSo() throws {
  #expect(
    try notJudged("[SITE, .target(name: \"Page\")]", using: [])
      == "no other target judged for the plugin: no --uses-typedhtml; ")
}

/// It was told of no target that reaches TypedHTML, so it cannot say of one that it does not.
@Test func aRunToldOfNoTargetReachingTypedHTMLRefusesNoUnlintedLine() throws {
  #expect(
    try notJudged(
      "[SITE, .target(name: \"Tool\")]", config: "--unlinted Tool: writes no page\n", using: [])
      == "no other target judged for the plugin: no --uses-typedhtml; ")
}

@Test func anUnlintedTargetPassesAndTheSummaryNamesItWithItsReason() throws {
  let config = "--unlinted Tool: writes no page\n--unlinted Kit: reads files, builds no page\n"
  let site = try run("Site", config: config)
  #expect(site.findings == [])
  #expect(
    site.output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; 2 targets judged for the plugin (Site, SiteTests); 2 unlinted (Kit: reads files, builds no page; Tool: writes no page); target Site builds with warnings as errors"
    ])
  #expect(
    try run("SiteTests", config: config).output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; targets judged for the plugin by the run of target Site; target SiteTests builds with warnings as errors"
    ])
}

@Test(arguments: [
  (
    "--unlinted Tool\n",
    "/p/typedhtml-lint.txt:1: error: --unlinted takes <target>: <reason>: say why the target builds no page"
  ),
  (
    "--unlinted Tool: \n",
    "/p/typedhtml-lint.txt:1: error: --unlinted takes <target>: <reason>: say why the target builds no page"
  ),
  (
    "--unlinted Tool: writes no page\n--unlinted Gone: moved\n",
    "/p/typedhtml-lint.txt:2: error: --unlinted Gone: the manifest, as far as it is read, declares no .target, .executableTarget or .testTarget named Gone, and none of that name reaches TypedHTML; delete this line"
  ),
  (
    "--unlinted Tool: writes no page\n--unlinted Kit: reads files\n--unlinted Tool: writes text\n",
    "/p/typedhtml-lint.txt:3: error: --unlinted Tool: line 1 names Tool too, and one reason would be lost; delete one of the two"
  ),
  (
    "--unlinted Bin: prebuilt\n",
    "/p/typedhtml-lint.txt:1: error: --unlinted Bin: the manifest, as far as it is read, declares no .target, .executableTarget or .testTarget named Bin, and none of that name reaches TypedHTML; delete this line"
  ),
  (
    "--unlinted Site: builds pages\n",
    "/p/typedhtml-lint.txt:1: error: --unlinted Site: Site applies the TypedHTMLLint plugin; delete this line"
  ),
])
func anUnlintedLineIsRefusedAtItsPlace(text: String, refusal: String) {
  let error = #expect(throws: LintUsageError.self) { try run("Site", config: text) }
  #expect(error?.description == refusal)
}

/// A target whose name the reader cannot follow may be the one an `--unlinted` line names, so the line is taken.
@Test func anUnlintedLineForATargetTheReaderCannotNameIsTaken() throws {
  let text = manifest.replacingOccurrences(
    of: #".executableTarget(name: "Tool")"#, with: ".executableTarget(name: toolName())")
  #expect(throws: Never.self) {
    try run("Site", config: "--unlinted Tool: writes no page\n", manifest: text)
  }
}

/// A line that names a target SwiftPM says reaches TypedHTML is taken where the reader does not find it: a helper is given
/// its name.
@Test(arguments: ["--unlinted Page: writes text\n", "--unstyled Page: drawn by nothing\n"])
func aLineForATargetThatSwiftPMAloneNamesIsTaken(config: String) throws {
  let text = manifest + "\npackage.targets.append(.init(name: \"Page\"))"
  #expect(throws: Never.self) {
    try run("Site", config: config, manifest: text, using: ["Site", "SiteTests", "Page"])
  }
  #expect(throws: LintUsageError.self) { try run("Site", config: config, manifest: text) }
}

/// A line of `typedhtml-lint.txt` for a target whose lists are not followed is taken, as it may apply the plugin.
@Test(arguments: ["--unlinted Page: writes text\n", "--unstyled Page: drawn by nothing\n"])
func aLineForATargetThatAMethodChangesIsTaken(config: String) throws {
  let text =
    manifest
    + "\nextension Target { func linted() -> Target { plugins = lint; return self } }\npackage.targets.append(.target(name: \"Page\", path: \"P\").linted())"
  #expect(throws: Never.self) {
    try run("Site", config: config, manifest: text, using: ["Site", "SiteTests", "Page"])
  }
}

private func runWithKit(config: String = "") throws -> LintResult {
  let text = """
    let lint: [Target.PluginUsage] = [\(lintPlugin)]; let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
    let package = Package(
      name: "site",
      targets: [
        .target(name: "Site", swiftSettings: strict, plugins: lint),
        .target(name: "Console", plugins: [\(lintPlugin), .plugin(name: "CiderLint", package: "cider-ui")]),
        .executableTarget(name: "Seed"),
      ]
    )
    """
  let targets = manifestTargets(text)
  let needs = ["Site", "Console", "Seed"].map {
    LintTarget.KitPlugin(target: $0, package: "cider-ui", plugin: "CiderLint")
  }
  return lint(
    [(path: "/p/Sources/Site/Page.swift", text: "func page() {}\n")], partSources: [],
    printsCounts: false,
    target: LintTarget(
      name: "Site", manifest: (path: "/p/Package.swift", text: text),
      config: try LintConfig(
        config, file: "/p/typedhtml-lint.txt", pathKind: { _ in .file }, targets: targets),
      usingTypedHTML: ["Site", "Console", "Seed"], kitPlugins: needs))
}

/// Decision 60: a target reaching a kit applies the plugin the kit's typedhtml-kit.txt names, an unlinted one too.
@Test func aTargetReachingAKitWithoutItsPluginIsRefusedUnlintedOrNot() throws {
  let refusal = { (target: String, line: Int) in
    "/p/Package.swift:\(line): error: target \(target) depends on cider-ui, whose kit is checked by its CiderLint plugin: add .plugin(name: \"CiderLint\", package: \"cider-ui\") to its plugins: (or, where the manifest gives that dependency a name: of its own, that name as the package:)"
  }
  #expect(
    try runWithKit().findings == [
      "/p/Package.swift:7: error: target Seed builds without the TypedHTMLLint plugin: add \(lintPlugin) to its plugins:, or name it in typedhtml-lint.txt as --unlinted Seed: <why it builds no page>",
      refusal("Site", 5), refusal("Seed", 7),
    ])
  #expect(
    try runWithKit(config: "--unlinted Seed: seeds a database\n").findings == [
      refusal("Site", 5), refusal("Seed", 7),
    ])
}

@Test func aTargetReachingAKitThatIsNotReadIsToldForItsPlugin() throws {
  let text =
    "let package = Package(name: \"site\", targets: [.target(name: \"Site\", swiftSettings: [.treatAllWarnings(as: .error)], plugins: [\(lintPlugin)]), .init(name: \"Page\")])"
  let result = lint(
    [(path: "/p/Sources/Site/Page.swift", text: "func page() {}\n")], partSources: [],
    printsCounts: false,
    target: LintTarget(
      name: "Site", manifest: (path: "/p/Package.swift", text: text), config: .empty,
      usingTypedHTML: ["Site"],
      kitPlugins: [
        LintTarget.KitPlugin(target: "Page", package: "cider-ui", plugin: "CiderLint")
      ]))
  #expect(
    result.output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; 1 targets judged for the plugin (Site); 1 targets not judged (Page for CiderLint: the reader does not follow where the manifest declares it); target Site builds with warnings as errors; \(advice)"
    ])
}

@Test(arguments: [
  ("--plugin CiderLint\n\n--plugin Other\n", ["CiderLint", "Other"]),
  ("--plugin CiderLint\r\n--plugin Other\r\n", ["CiderLint", "Other"]),
  ("", []),
])
func aKitFileNamesItsPlugins(text: String, plugins: [String]) throws {
  #expect(try kitPlugins(text, file: "/k/typedhtml-kit.txt") == plugins)
}

@Test func aKitFileLineOfAnotherKindIsRefusedAtItsPlace() {
  #expect(
    throws: LintUsageError.configLine(
      place: "/k/typedhtml-kit.txt:2",
      "a kit's typedhtml-kit.txt takes --plugin <name>, the name of the kit's lint plugin")
  ) { try kitPlugins("--plugin CiderLint\n--plugins CiderLint\n", file: "/k/typedhtml-kit.txt") }
}

/// A space around the target's name in an --unlinted line is not part of the name.
@Test(arguments: ["--unlinted Kit : reads files\n", "--unlinted  Kit: reads files\n"])
func anUnlintedLinesNameIsReadWithoutTheSpaceAroundIt(config: String) throws {
  #expect(try run("Site", config: config).findings.contains { $0.contains("Kit") } == false)
}
