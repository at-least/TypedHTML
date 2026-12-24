import SourceRules
import Testing

// Decisions 46 and 47: a list has the item in every build, lacks it, or is not followed, which refuses nothing.

/// The constants of a manifest, on one line, but the one that `body`, from line 2 on, declares itself.
private func manifest(_ body: String) -> String {
  [
    "import PackageDescription", "let ci = Context.environment[\"CI\"] != nil",
    "let html: Target.Dependency = .product(name: \"TypedHTML\", package: \"typed-html\")",
    "let lint: [Target.PluginUsage] = [.plugin(name: \"TypedHTMLLint\", package: \"typed-html\")]",
    "let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]",
  ].filter { line in
    !["lint", "strict"].contains { name in
      line.hasPrefix("let \(name)")
        && ["let \(name):", "var \(name):", "func \(name)("].contains(where: body.contains)
    }
  }.joined(separator: "; ") + "\n" + body
}

/// Each target with whether it applies the plugin and whether it builds with warnings as errors; what is not followed
/// with its line.
private func answers(_ body: String) -> [String] {
  let text = manifest(body)
  let short = { (why: String) in
    why.replacing("its plugins: is not followed at line ", with: "plugins ")
      .replacing("its swiftSettings: is not followed at line ", with: "settings ")
      .replacing(":", with: "", maxReplacements: 1)
      .replacing(
        "a change of .plugins other than a plain assignment in a loop over package.targets, at the top level, that takes the target for sure",
        with: "CHANGE"
      ).replacing(
        "a change of .swiftSettings other than a plain assignment in a loop over package.targets, at the top level, that takes the target for sure",
        with: "CHANGE")
  }
  return manifestTargets(text).map { target in
    let plugins =
      switch target.lint {
      case .applied: "applied"
      case .omitted: "omitted"
      case .unread(let why): short(why)
      }
    guard let name = target.name else { return "- \(plugins)" }
    let settings =
      switch warningsAsErrors(manifest: text, target: name) {
      case .set: "set"
      case .refused: "refused"
      case .unread(let why): short(why)
      }
    return "\(name) \(plugins), \(settings)"
  }
}

@Test(arguments: [
  (
    // if around loop takes from tests
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .testTarget(name: "SiteTests", dependencies: ["Site"], swiftSettings: strict, plugins: lint)])
    if ci {
      for target in package.targets where target.type == .test { target.plugins = [] }
    }
    """,
    ["Site applied, set", "SiteTests plugins 4 CHANGE, set"]
  ),
  (
    // if around loop takes all
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    if ci {
      for target in package.targets { target.plugins = [] }
    }
    """,
    ["Site plugins 4 CHANGE, set", "Page plugins 4 CHANGE, set"]
  ),
  (
    // if around loop gives
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    if !ci {
      for target in package.targets { target.plugins = lint }
    }
    """,
    ["Site plugins 4 CHANGE, set", "Page applied, set"]
  ),
  (
    // func dependency param literal name
    """
    func pages(on html: Target.Dependency) -> [Target] {
      [.target(name: "Page", dependencies: [html])]
    }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)] + pages(on: html))
    """,
    ["Page omitted, refused", "Site applied, set"]
  ),
  (
    // func dependencies param name
    """
    func page(_ name: String, dependencies: [Target.Dependency] = []) -> Target {
      .target(name: name, dependencies: dependencies)
    }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), page("Page", dependencies: [html])])
    """,
    ["- its name is no literal the reader follows", "Site applied, set"]
  ),
  (
    // append plugin
    """
    var lint: [Target.PluginUsage] = []
    lint.append(.plugin(name: "TypedHTMLLint", package: "typed-html"))
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: [.plugin(name: "TypedHTMLLint", package: "typed-html")])])
    """,
    ["Site plugins 2 lint is a var, which may change, set", "Page applied, set"]
  ),
  (
    // if append plugin
    """
    var lint: [Target.PluginUsage] = []
    if Context.environment["CI"] == nil { lint.append(.plugin(name: "TypedHTMLLint", package: "typed-html")) }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: [.plugin(name: "TypedHTMLLint", package: "typed-html")])])
    """,
    ["Site plugins 2 lint is a var, which may change, set", "Page applied, set"]
  ),
  (
    // pluseq uncond
    """
    var lint: [Target.PluginUsage] = []
    lint += [.plugin(name: "TypedHTMLLint", package: "typed-html")]
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: [.plugin(name: "TypedHTMLLint", package: "typed-html")])])
    """,
    ["Site plugins 2 lint is a var, which may change, set", "Page applied, set"]
  ),
  (
    // settings closure
    """
    let strict: [SwiftSetting] = {
      var settings: [SwiftSetting] = [.treatAllWarnings(as: .error)]
      if Context.environment["CI"] != nil { settings.append(.define("CI")) }
      return settings
    }()
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    [
      "Site applied, settings 2 what { var settings: [SwiftSetting] = [.treatAllWarnings(as: .error… gives"
    ]
  ),
  (
    // settings append
    """
    var strict: [SwiftSetting] = []
    strict.append(.treatAllWarnings(as: .error))
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site applied, settings 2 strict is a var, which may change"]
  ),
  (
    // settings pluseq
    """
    var strict: [SwiftSetting] = [.define("A")]
    strict += [.treatAllWarnings(as: .error)]
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site applied, settings 2 strict is a var, which may change"]
  ),
  (
    // settings flatMap
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: [strict, [.define("A")]].flatMap { $0 }, plugins: lint)])
    """,
    ["Site applied, settings 2 what [strict, [.define(\"A\")]].flatMap { $0 } gives"]
  ),
  (
    // settings call given
    """
    func with(_ more: [SwiftSetting]) -> [SwiftSetting] { more + [.define("A")] }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: with(strict), plugins: lint)])
    """,
    ["Site applied, settings 3 what with(strict) gives"]
  ),
  (
    // settings same name
    """
    enum Site { static let settings: [SwiftSetting] = [.treatAllWarnings(as: .error)] }
    enum Tool { static let settings: [SwiftSetting] = [] }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: Site.settings, plugins: lint)])
    """,
    ["Site applied, settings 2 settings is declared more than once"]
  ),
  (
    // settings ifexpr
    """
    let strict: [SwiftSetting] = if Context.environment["CI"] != nil { [.treatAllWarnings(as: .error), .define("CI")] } else { [.treatAllWarnings(as: .error)] }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site applied, set"]
  ),
  (
    // settings loop append
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], plugins: lint)])
    for target in package.targets {
      var settings = target.swiftSettings ?? []
      settings.append(.treatAllWarnings(as: .error))
      target.swiftSettings = settings
    }
    """,
    ["Site applied, settings 4 settings is a var, which may change"]
  ),
  (
    // settings base shadow
    """
    let settings: [SwiftSetting] = [.treatAllWarnings(as: .error)]
    func tool() -> Target {
      let settings: [SwiftSetting] = [.define("T")]
      return .target(name: "T", swiftSettings: settings)
    }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: settings, plugins: lint)])
    """,
    [
      "T omitted, settings 2 settings is declared more than once",
      "Site applied, settings 2 settings is declared more than once",
    ]
  ),
  (
    // loop filter
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    for target in package.targets { target.plugins = target.plugins?.filter { _ in !ci } }
    """,
    [
      "Site plugins 3 what target.plugins?.filter { _ in !ci } gives, set",
      "Page plugins 3 what target.plugins?.filter { _ in !ci } gives, set",
    ]
  ),
  (
    // loop over constant
    """
    let targets: [Target] = [.target(name: "Site", dependencies: [html], swiftSettings: strict), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)]
    for target in targets { target.plugins = lint }
    let package = Package(name: "site", targets: targets)
    """,
    ["Site plugins 3 CHANGE, set", "Page applied, set"]
  ),
  (
    // filter forEach
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    package.targets.filter { $0.type != .plugin }.forEach { $0.plugins = lint }
    """,
    ["Site plugins 3 CHANGE, set", "Page applied, set"]
  ),
  (
    // map
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    package.targets = package.targets.map { target in
      target.plugins = lint
      return target
    }
    """,
    ["Site plugins 4 CHANGE, set", "Page applied, set"]
  ),
  (
    // first where
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    package.targets.first { $0.name == "Site" }?.plugins = lint
    """,
    ["Site plugins 3 CHANGE, set", "Page applied, set"]
  ),
  (
    // guard func
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .testTarget(name: "SiteTests", dependencies: ["Site"], swiftSettings: strict, plugins: lint)])
    @MainActor func strip() {
      for target in package.targets where target.type == .test { target.plugins = [] }
    }
    if ci { strip() }
    """,
    ["Site applied, set", "SiteTests plugins 4 CHANGE, set"]
  ),
  (
    // closure dependency
    """
    let make: (Target.Dependency) -> [Target] = { html in [.target(name: "Page", dependencies: [html])] }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)] + make(html))
    """,
    ["Page omitted, refused", "Site applied, set"]
  ),
  (
    // kit none judging
    """
    func lint() -> [Target.PluginUsage] { [.plugin(name: "TypedHTMLLint", package: "typed-html")] }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint()), .target(name: "Page", dependencies: [html], swiftSettings: strict)])
    """,
    ["Site plugins 3 what lint() gives, set", "Page omitted, set"]
  ),
  (
    // dep append const
    """
    var kits: [Target.Dependency] = []
    if ci { kits.append(.target(name: "Page")) }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html] + kits, swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site applied, set", "Page applied, set"]
  ),
  (
    // if loop settings
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], plugins: lint)])
    if ci {
      for target in package.targets { target.swiftSettings = strict }
    }
    """,
    ["Site applied, settings 4 CHANGE"]
  ),
  (
    // site in dep func
    """
    @MainActor func site(on html: Target.Dependency) -> Target {
      .target(name: "Site", dependencies: [html], plugins: lint)
    }
    let package = Package(name: "site", targets: [site(on: html)])
    """,
    ["Site applied, refused"]
  ),
])
func eachShapeOfAManifestIsReadWholeOrToldAsNotFollowed(body: String, said: [String]) {
  #expect(answers(body) == said)
}

private let site =
  "let package = Package(name: \"site\", targets: [.target(name: \"Site\", swiftSettings: SETTINGS, plugins: PLUGINS)])"

/// A list whose every way has the item has it, one read whole without it lacks it, and a name that may be another's, or a
/// call that may be the manifest's own, is not followed.
@Test(arguments: [
  ("", "lint", "strict", "Site applied, set"),
  ("", "ci ? lint : lint + []", "ci ? strict : [.define(\"A\")] + strict", "Site applied, set"),
  ("", "if ci { lint } else { [] }", "strict", "Site plugins 2 the ways of a choice differ, set"),
  ("", "if ci { [] } else { [] }", "[] as [SwiftSetting]", "Site omitted, refused"),
  ("", "[\"TypedHTMLLint\", \"Gen\"]", "strict", "Site applied, set"),
  ("", "[\"Gen\"]", "strict", "Site omitted, set"),
  ("", "lint", ".strict", "Site applied, settings 2 what .strict gives"),
  ("", "lint", "[.unsafeFlags([\"-warnings-as-errors\"] + more)]", "Site applied, set"),
  ("", "lint", "[.unsafeFlags([\"-g\"] + [\"-O\"])]", "Site applied, refused"),
  ("", "lint", "[.unsafeFlags(more)]", "Site applied, settings 2 what more gives"),
  (
    "", "lint", "strict + (ci ? [.treatAllWarnings(as: .warning)] : [])",
    "Site applied, settings 2 the ways of a choice differ"
  ),
  ("", "lint", "strict + [.treatAllWarnings(as: .warning)]", "Site applied, refused"),
  (
    "", "lint", "[.treatAllWarnings(as: level)]",
    "Site applied, settings 2 what .treatAllWarnings(as: level) gives"
  ),
  (
    "extension SwiftSetting { static func define(_ name: String) -> SwiftSetting { more } }",
    "lint",
    "[.define(\"A\")]", "Site applied, settings 3 what .define(\"A\") gives"
  ),
  (
    "func other(settings: [SwiftSetting]) {}; let settings: [SwiftSetting] = []", "lint",
    "settings",
    "Site applied, settings 2 settings is declared more than once"
  ),
  (
    "struct Kit { init(settings: [SwiftSetting]) {} }; let settings: [SwiftSetting] = []", "lint",
    "settings", "Site applied, settings 2 settings is declared more than once"
  ),
  (
    "let made = names.map { settings in settings }; let settings: [SwiftSetting] = []", "lint",
    "settings", "Site applied, settings 2 settings is declared more than once"
  ),
  ("var all = lint; all += [.plugin(name: \"Gen\")]", "all", "strict", "Site applied, set"),
  (
    "var all = lint; all.removeAll()", "all", "strict",
    "Site plugins 2 all is a var, which may change, set"
  ),
  (
    "var all = strict; all.append(.treatAllWarnings(as: .warning))", "lint", "all",
    "Site applied, settings 2 all is a var, which may change"
  ),
  ("enum Shared { static let plugins = lint }", "Shared.plugins", "strict", "Site applied, set"),
])
func aListIsReadByEachWayItCanFall(before: String, plugins: String, settings: String, said: String)
{
  let site = site.replacing("SETTINGS", with: settings).replacing("PLUGINS", with: plugins)
  #expect(answers(before.isEmpty ? site : before + "\n" + site) == [said])
}

/// A loop at the top level counts for the targets that stand in the package before it, and not where it may be left early
/// or a change of another shape follows, before it in the text too. What only reads the property changes nothing.
@Test(arguments: [
  ("", "for t in package.targets { t.plugins = lint }", "Site applied, set"),
  (
    "",
    "for t in package.targets { t.plugins = lint }\npackage.targets.append(.target(name: \"Page\"))",
    "Site applied, set; Page plugins 3 CHANGE, refused"
  ),
  (
    "", "for t in package.targets { if ci { continue }; t.plugins = lint }",
    "Site plugins 3 CHANGE, set"
  ),
  (
    "func strip() { for t in package.targets { t.plugins = [] } }\n",
    "for t in package.targets { t.plugins = lint }\nif ci { strip() }",
    "Site plugins 2 CHANGE, set"
  ),
  (
    "", "for t in package.targets where t.type == .test && ci { t.plugins = lint }",
    "Site omitted, set"
  ),
  (
    "", "for t in package.targets where t.type == .test || ci { t.plugins = lint }",
    "Site plugins 3 CHANGE, set"
  ),
  ("", "for t in package.targets where t.plugins == nil { print(t.name) }", "Site omitted, set"),
  (
    "", "for t in package.targets { t.plugins = (t.plugins ?? []) + lint }",
    "Site applied, set"
  ),
  (
    "", "for t in package.targets { t.swiftSettings?.append(.treatAllWarnings(as: .warning)) }",
    "Site omitted, settings 3 CHANGE"
  ),
  (
    "", "for t in package.targets { t.swiftSettings?.append(.define(\"A\")) }",
    "Site omitted, set"
  ),
])
func aLoopCountsWhereItAlwaysTakesTheTarget(before: String, after: String, said: String) {
  let site = site.replacing("SETTINGS", with: "strict").replacing(", plugins: PLUGINS", with: "")
  #expect(answers("\(before)\(site)\n\(after)").joined(separator: "; ") == said)
}

/// Two calls of one name are one target, which has what both have.
@Test func aTargetDeclaredTwiceHasWhatBothHave() {
  let declared = { (second: String) in
    "let site: Target = ci ? .target(name: \"Site\", swiftSettings: strict, plugins: lint) : .target(name: \"Site\", swiftSettings: strict, plugins: \(second))"
  }
  #expect(answers(declared("lint")) == ["Site applied, set"])
  #expect(
    answers(declared("[]")) == [
      "Site plugins 2 the manifest declares the target more than once, set"
    ])
}

/// A function that makes a target anew of the one it is given may give it other lists.
@Test func aTargetMadeOfAnotherIsNotFollowed() {
  let text =
    "func linted(_ t: Target) -> Target { .target(name: t.name, swiftSettings: strict, plugins: lint) }\nlet package = Package(name: \"site\", targets: [linted(.target(name: \"Site\", path: \"S\"))])"
  let what = "a target is made of another, by its name"
  #expect(
    answers(text) == [
      "- its name is no literal the reader follows", "Site plugins 2 \(what), settings 2 \(what)",
    ])
}

/// Cut anywhere, or without any one of its marks, a manifest is read without trapping: the compiler says it is no Swift.
@Test func aManifestWithAMarkMissingIsRead() {
  let text = """
    func page(_ name: String, on: [Target.Dependency] = []) -> Target { .target(name: name) }
    var lint: [Target.PluginUsage] = if ci { [.plugin(name: "TypedHTMLLint")] } else { [] as [T] }
    lint.append(.plugin(name: "Gen", package: ci ? "a" : "b")); let (a, b) = (1, 2)
    let package = Package(targets: [.target(name: "Site", swiftSettings: s ?? [.unsafeFlags(["-g"], .when(x))], plugins: lint)] + n.map { n in page(n) })
    for t in package.targets where t.type != .test && t.name == "Site" { t.plugins? += (t.plugins ?? []) }
    #if os(Linux)
    package.targets.forEach { $0.swiftSettings![0] = .treatWarning("DeprecatedDeclaration", as: .error) }
    #endif
    """
  let marks = text.indices.filter { !text[$0].isLetter }
  let cut = marks.map { String(text[..<$0]) }
  let missing = marks.map { String(text[..<$0] + text[text.index(after: $0)...]) }
  #expect(cut.count > 200)
  for text in cut + missing + [".name", ".plugins", ".target(", "let", "func", "in"] {
    _ = manifestTargets(text)
    _ = warningsAsErrors(manifest: text, target: "Site")
  }
}

/// A manifest of many targets, and one that nests without end, are read in the time and on the stack a run has.
@Test func aLongOrDeepManifestIsRead() {
  let targets = (0..<400).map { ".target(name: \"T\($0)\", dependencies: [html], plugins: lint)," }
  let long =
    "let package = Package(targets: [\n\(targets.joined(separator: "\n"))])\nfor t in package.targets { t.swiftSettings = strict }"
  #expect(manifestTargets(manifest(long)).filter(\.lint.isApplied).count == 400)
  #expect(warningsAsErrors(manifest: manifest(long), target: "T399") == .set)
  let deep = String(repeating: "(", count: 5000) + String(repeating: ")", count: 5000)
  let nested = site.replacing("SETTINGS", with: "strict").replacing("PLUGINS", with: deep)
  #expect(answers(nested) == ["Site plugins 2 it nests over 64 deep, set"])
}
