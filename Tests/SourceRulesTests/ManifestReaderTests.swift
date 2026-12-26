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
    why.replacing("plugins: not followed at line ", with: "plugins ")
      .replacing("swiftSettings: not followed at line ", with: "settings ")
      .replacing(":", with: "", maxReplacements: 1)
      .replacing(
        "is used other than as <t>.plugins = … in a loop over package.targets at the top level",
        with: "USED"
      ).replacing(
        "is used other than as <t>.swiftSettings = … in a loop over package.targets at the top level",
        with: "USED"
      ).replacing(
        "what is done to the target, or to a list or a name that gives it", with: "DONE"
      ).replacing(
        "package.targets is used other than by append, insert, += or a loop over it whole",
        with: "REPLACED")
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
    ["Site plugins 4 plugins USED, set", "SiteTests plugins 4 plugins USED, set"]
  ),
  (
    // if around loop takes all
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    if ci {
      for target in package.targets { target.plugins = [] }
    }
    """,
    ["Site plugins 4 plugins USED, set", "Page plugins 4 plugins USED, set"]
  ),
  (
    // if around loop gives
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    if !ci {
      for target in package.targets { target.plugins = lint }
    }
    """,
    ["Site plugins 4 plugins USED, set", "Page plugins 4 plugins USED, set"]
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
    ["Site applied, settings 4 swiftSettings USED"]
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
    ["Site plugins 2 DONE, settings 2 DONE", "Page plugins 2 DONE, settings 2 DONE"]
  ),
  (
    // filter forEach
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    package.targets.filter { $0.type != .plugin }.forEach { $0.plugins = lint }
    """,
    [
      "Site plugins 3 plugins USED, settings 3 REPLACED",
      "Page plugins 3 plugins USED, settings 3 REPLACED",
    ]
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
    [
      "Site plugins 4 plugins USED, settings 3 REPLACED",
      "Page plugins 4 plugins USED, settings 3 REPLACED",
    ]
  ),
  (
    // first where
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    package.targets.first { $0.name == "Site" }?.plugins = lint
    """,
    [
      "Site plugins 3 plugins USED, settings 3 REPLACED",
      "Page plugins 3 plugins USED, settings 3 REPLACED",
    ]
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
    ["Site plugins 4 plugins USED, set", "SiteTests plugins 4 plugins USED, set"]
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
    ["Site applied, settings 4 swiftSettings USED"]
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

private let doneOtherwise: [(body: String, said: [String])] = [
  (
    // a condition that a constant gives
    """
    let release: BuildSettingCondition = .when(configuration: .release)
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: [.treatAllWarnings(as: .error, release)], plugins: lint)])
    """,
    ["Site applied, settings 3 what .treatAllWarnings(as: .error, release) gives"]
  ),
  (
    // a condition of the flags that a constant gives
    """
    let release: BuildSettingCondition = .when(configuration: .release)
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: [.unsafeFlags(["-warnings-as-errors"], release)], plugins: lint)])
    """,
    ["Site applied, settings 3 what .unsafeFlags([\"-warnings-as-errors\"], release) gives"]
  ),
  (
    // a condition with its type
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: [.treatAllWarnings(as: .error, BuildSettingCondition.when(configuration: .release))], plugins: lint)])
    """,
    ["Site applied, refused"]
  ),
  (
    // a condition or none
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: [.treatAllWarnings(as: .error, ci ? .when(configuration: .release) : nil)], plugins: lint)])
    """,
    [
      "Site applied, settings 2 what .treatAllWarnings(as: .error, ci ? .when(configuration: .… gives"
    ]
  ),
  (
    // a method that gives the plugin
    """
    extension Target {
      @discardableResult @MainActor func linted() -> Target { plugins = (plugins ?? []) + lint; return self }
    }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict).linted(), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site plugins 5 DONE, settings 5 DONE", "Page plugins 3 plugins USED, set"]
  ),
  (
    // a method that gives the settings
    """
    extension Target {
      @MainActor func strictly() -> Target { swiftSettings = strict; return self }
    }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], plugins: lint).strictly(), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site plugins 5 DONE, settings 5 DONE", "Page applied, settings 3 swiftSettings USED"]
  ),
  (
    // a function that makes another target of it
    """
    @MainActor func linted(_ target: Target) -> Target {
      let name = target.name
      return .target(name: name, dependencies: target.dependencies, swiftSettings: strict, plugins: lint)
    }
    let package = Package(name: "site", targets: [.target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint), linted(.target(name: "Site", dependencies: [html]))])
    """,
    [
      "- its name is no literal the reader follows", "Page applied, set",
      "Site plugins 6 DONE, settings 6 DONE",
    ]
  ),
  (
    // the same of a constant
    """
    @MainActor func linted(_ target: Target) -> Target {
      let name = target.name
      return .target(name: name, dependencies: target.dependencies, swiftSettings: strict, plugins: lint)
    }
    let site: Target = .target(name: "Site", dependencies: [html])
    let package = Package(name: "site", targets: [.target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint), linted(site)])
    """,
    [
      "- its name is no literal the reader follows", "Site plugins 6 DONE, settings 6 DONE",
      "Page applied, set",
    ]
  ),
  (
    // the same of each of a list
    """
    @MainActor func linted(_ target: Target) -> Target {
      let name = target.name
      return .target(name: name, dependencies: target.dependencies, swiftSettings: strict, plugins: lint)
    }
    let pages: [Target] = [.target(name: "Site", dependencies: [html])]
    let package = Package(name: "site", targets: [.target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)] + pages.map(linted))
    """,
    [
      "- its name is no literal the reader follows", "Site plugins 6 DONE, settings 6 DONE",
      "Page applied, set",
    ]
  ),
  (
    // other targets assigned
    """
    @MainActor func page(_ name: String, _ needs: [Target.Dependency]) -> Target {
      .target(name: name, dependencies: needs, swiftSettings: strict, plugins: lint)
    }
    let package = Package(name: "site", targets: [.target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Site", dependencies: [html])])
    package.targets = package.targets.map { page($0.name, $0.dependencies) }
    """,
    [
      "- its name is no literal the reader follows", "Page plugins 6 REPLACED, settings 6 REPLACED",
      "Site plugins 6 REPLACED, settings 6 REPLACED",
    ]
  ),
  (
    // the same in a method of the package's
    """
    @MainActor func page(_ name: String, _ needs: [Target.Dependency]) -> Target {
      .target(name: name, dependencies: needs, swiftSettings: strict, plugins: lint)
    }
    extension Package {
      @MainActor func linted() { targets = targets.map { page($0.name, $0.dependencies) } }
    }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html])])
    package.linted()
    """,
    ["- its name is no literal the reader follows", "Site plugins 6 REPLACED, settings 6 REPLACED"]
  ),
  (
    // a method called on the package as it is made
    """
    @MainActor func page(_ name: String, _ needs: [Target.Dependency]) -> Target {
      .target(name: name, dependencies: needs, swiftSettings: strict, plugins: lint)
    }
    extension Package {
      @MainActor func linted() -> Package {
        Package(name: name, dependencies: dependencies, targets: targets.map { page($0.name, $0.dependencies) })
      }
    }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html])]).linted()
    """,
    ["- its name is no literal the reader follows", "Site plugins 10 DONE, settings 10 DONE"]
  ),
  (
    // a target( of the manifest's own
    """
    extension Target {
      @MainActor static func target(name: String, needs: [Target.Dependency]) -> Target {
        .target(name: name, dependencies: needs, swiftSettings: strict, plugins: lint)
      }
    }
    let package = Package(name: "site", targets: [.target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Site", needs: [html])])
    """,
    [
      "- its name is no literal the reader follows",
      "Page plugins 7 the manifest declares a target of its own, settings 7 the manifest declares a target of its own",
      "Site plugins 7 the manifest declares a target of its own, settings 7 the manifest declares a target of its own",
    ]
  ),
  (
    // a method that takes the plugin away
    """
    extension Target {
      @MainActor func bare() -> Target { plugins = []; return self }
    }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint).bare(), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site plugins 5 DONE, settings 5 DONE", "Page plugins 3 plugins USED, set"]
  ),
  (
    // a where with a bracket
    """
    let local = true
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    for target in package.targets where !(local && target.type == .test && local) { target.plugins = [] }
    """,
    ["Site plugins 4 plugins USED, set", "Page plugins 4 plugins USED, set"]
  ),
  (
    // an assignment of two
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    for target in package.targets { (target.plugins, target.path) = ([], nil) }
    """,
    ["Site plugins 3 plugins USED, set", "Page plugins 3 plugins USED, set"]
  ),
  (
    // a key path
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    for target in package.targets { target[keyPath: \\.plugins] = [] }
    """,
    ["Site plugins 3 plugins USED, set", "Page plugins 3 plugins USED, set"]
  ),
  (
    // an inout argument
    """
    func empty(_ list: inout [Target.PluginUsage]?) { list = [] }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    empty(&package.targets[0].plugins)
    """,
    [
      "Site plugins 4 plugins USED, settings 4 REPLACED",
      "Page plugins 4 plugins USED, settings 4 REPLACED",
    ]
  ),
  (
    // a mere read
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    let count = package.targets.filter { $0.plugins?.isEmpty ?? true }.count
    """,
    [
      "Site plugins 3 plugins USED, settings 3 REPLACED",
      "Page plugins 3 plugins USED, settings 3 REPLACED",
    ]
  ),
  (
    // a computed var
    """
    var strict: [SwiftSetting] { [.treatAllWarnings(as: .error)] }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site applied, settings 2 strict is a var that is computed, or given its value later"]
  ),
  (
    // a setting that a constant function gives
    """
    extension SwiftSetting { static let checked: @Sendable (Bool) -> SwiftSetting = { _ in .treatAllWarnings(as: .error) } }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: [.checked(true)], plugins: lint)])
    """,
    ["Site applied, settings 3 what .checked(true) gives"]
  ),
  (
    // a loop over a constant
    """
    let targets: [Target] = [.target(name: "Site"), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)]
    for target in targets { target.dependencies = [html]; target.plugins = lint; target.swiftSettings = strict }
    let package = Package(name: "site", targets: targets)
    """,
    ["Page plugins 2 DONE, settings 2 DONE"]
  ),
  (
    // a read by index
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    print(package.targets[0].plugins![0])
    """,
    [
      "Site plugins 3 plugins USED, settings 3 REPLACED",
      "Page plugins 3 plugins USED, settings 3 REPLACED",
    ]
  ),
  (
    // a second assignment that adds
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    for target in package.targets {
      target.plugins = target.plugins ?? []
      target.plugins! += lint
    }
    """,
    ["Site plugins 5 plugins USED, set", "Page plugins 5 plugins USED, set"]
  ),
  (
    // a method that adds both
    """
    extension Target {
      @MainActor func linted() -> Target {
        plugins = (plugins ?? []) + lint
        swiftSettings = (swiftSettings ?? []) + strict
        return self
      }
    }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html]).linted(), .target(name: "Page", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    [
      "Site plugins 9 DONE, settings 9 DONE",
      "Page plugins 4 plugins USED, settings 5 swiftSettings USED",
    ]
  ),
  (
    // a label "in"
    """
    func path(in folder: String) -> String { folder }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], path: path(in: "Sources"), swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html])])
    let sources = path(in: "Sources")
    """,
    ["Site applied, set", "Page omitted, refused"]
  ),
  (
    // a label "in" of a subscript
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint), .target(name: "Page", dependencies: [html])])
    let sources = folders[in: "Sources"]
    """,
    ["Site applied, set", "Page omitted, refused"]
  ),
  (
    // a part of the targets replaced
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    package.targets.replaceSubrange(0..<1, with: [])
    """,
    ["Site plugins 3 REPLACED, settings 3 REPLACED"]
  ),
  (
    // the targets removed
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    package.targets.removeAll()
    """,
    ["Site plugins 3 REPLACED, settings 3 REPLACED"]
  ),
  (
    // a target removed
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    package.targets.remove(at: 0)
    """,
    ["Site plugins 3 REPLACED, settings 3 REPLACED"]
  ),
  (
    // the targets given to be changed
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    replace(&package.targets)
    """,
    ["Site plugins 3 REPLACED, settings 3 REPLACED"]
  ),
  (
    // the targets read
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    print(package.targets.count)
    """,
    ["Site plugins 3 REPLACED, settings 3 REPLACED"]
  ),
  (
    // a target of the targets
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    let first = package.targets[0]
    """,
    ["Site plugins 3 REPLACED, settings 3 REPLACED"]
  ),
  (
    // a loop over some of the targets
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    for t in package.targets.dropFirst() { print(t.name) }
    """,
    ["Site plugins 3 REPLACED, settings 3 REPLACED"]
  ),
  (
    // the targets of the package in its extension
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    extension Package { @MainActor func strip() { replace(&targets) } }
    """,
    ["Site plugins 3 REPLACED, settings 3 REPLACED"]
  ),
  (
    // the same where a parameter has the name
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    func names(targets: [Target]) -> Int { 0 }
    extension Package { @MainActor func strip() { replace(&targets) } }
    """,
    ["Site plugins 4 REPLACED, settings 4 REPLACED"]
  ),
  (
    // the same assigned with another
    """
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    extension Package { @MainActor func strip(targets more: [Target]) { (targets, name) = (more, "") } }
    """,
    ["Site plugins 3 REPLACED, settings 3 REPLACED"]
  ),
  (
    // targets that are the manifest's own names, a loop over all and more given
    """
    enum Tools { static let targets: [Target] = [] }
    func targets(_ more: [Target]) -> [Target] { more }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)] + Tools.targets + targets([]))
    for t in package.targets where t.name != "Gen" { print(t) }
    package.targets += targets([])
    """,
    ["Site applied, set"]
  ),
  (
    // a second name of one let
    """
    func tool() { let other = 1, strict: [SwiftSetting] = [] }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site applied, settings 1 strict is declared more than once"]
  ),
  (
    // a name after a tuple of one var
    """
    func tool() { var (a, b) = (1, 2), other: Int, strict: [SwiftSetting] = [] }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site applied, settings 1 strict is declared more than once"]
  ),
  (
    // the one declaration of a name after another
    """
    let other = 1, checked: [SwiftSetting] = []
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: checked, plugins: lint)])
    """,
    ["Site applied, settings 2 checked is declared after a \",\", where its value is not read"]
  ),
  (
    // a condition after a let is no declaration
    """
    if let ci = Context.environment["CI"], strict.count == 1 { print(ci) }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)])
    """,
    ["Site applied, set"]
  ),
  (
    // a target made of each of a loop
    """
    let package = Package(name: "site", targets: [])
    for t in [Target.target(name: "Site", dependencies: [html])] { package.targets.append(.target(name: t.name, dependencies: t.dependencies, swiftSettings: strict, plugins: lint)) }
    """,
    ["Site plugins 3 DONE, settings 3 DONE", "- its name is no literal the reader follows"]
  ),
  (
    // a target that a loop adds
    """
    let package = Package(name: "site", targets: [])
    for t in [Target.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: lint)] { package.targets.append(t) }
    """,
    ["Site applied, set"]
  ),
  (
    // a loop over pairs
    """
    let package = Package(name: "site", targets: [])
    for (_, t) in [(1, Target.target(name: "Site", dependencies: [html]))] { package.targets.append(linted(t)) }
    """,
    ["Site plugins 3 DONE, settings 3 DONE"]
  ),
  (
    // the plugins assigned with another, beside a constant of that name
    """
    let plugins = lint
    extension Target { @MainActor func bare() { (plugins, path) = ([], nil) } }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: plugins)])
    """,
    ["Site plugins 3 plugins USED, set"]
  ),
  (
    // the same in brackets of brackets
    """
    let plugins = lint
    extension Target { @MainActor func bare() { ((plugins, path), name) = (([], nil), "") } }
    let package = Package(name: "site", targets: [.target(name: "Site", dependencies: [html], swiftSettings: strict, plugins: plugins)])
    """,
    ["Site plugins 3 plugins USED, set"]
  ),
]

/// What the manifest does with a target, with a list or with a setting in another way than those followed is told,
/// whether it gives the item there or takes it away.
@Test(arguments: doneOtherwise)
func whatMayGiveAnItemOrTakeItAwayIsTold(body: String, said: [String]) {
  #expect(answers(body) == said)
}

private let site =
  "let package = Package(name: \"site\", targets: [.target(name: \"Site\", swiftSettings: SETTINGS, plugins: PLUGINS)])"

/// A list whose every way has the item has it, one read whole without it lacks it, and a name that may be another's, a
/// call that may be the manifest's own and a `var` are not followed. A plugin that a list gives is given whatever stands
/// beside it; warnings as errors may be taken back by what is not followed.
@Test(arguments: [
  ("", "lint", "strict", "Site applied, set"),
  ("", "ci ? lint : lint + []", "ci ? strict : [.define(\"A\")] + strict", "Site applied, set"),
  ("", "if ci { lint } else { [] }", "strict", "Site plugins 2 the ways of a choice differ, set"),
  ("", "if ci { [] } else { [] }", "[] as [SwiftSetting]", "Site omitted, refused"),
  ("", "[\"TypedHTMLLint\", \"Gen\"]", "strict", "Site applied, set"),
  ("", "[\"Gen\"]", "strict", "Site omitted, set"),
  ("", "lint", ".strict", "Site applied, settings 2 what .strict gives"),
  (
    "", "lint", "[.unsafeFlags([\"-warnings-as-errors\"] + more)]",
    "Site applied, settings 2 what more gives"
  ),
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
  (
    "var all = lint; all += [.plugin(name: \"Gen\")]", "all", "strict",
    "Site plugins 2 all is a var, which may change, set"
  ),
  ("", "lint + more", "strict", "Site applied, set"),
  ("", "lint", "strict + more", "Site applied, settings 2 what more gives"),
  (
    "", "lint", "[.unsafeFlags([\"-warnings-as-errors\", \"-no-warnings-as-errors\"])]",
    "Site applied, refused"
  ),
  (
    "", "lint", "[.unsafeFlags([\"-Werror\", \"DeprecatedDeclaration\"])]",
    "Site applied, settings 2 what \"-Werror\" gives"
  ),
  ("", "lint", "[.unsafeFlags([\"-warnings-as-errors\"], nil)]", "Site applied, set"),
  (
    "", "lint", "[.treatWarning(\"DeprecatedDeclaration\", as: .error, .when(traits: [\"T\"]))]",
    "Site applied, refused"
  ),
  ("", "lint", "[.newSetting(true)]", "Site applied, settings 2 what .newSetting(true) gives"),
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

/// A loop at the top level counts where it gives the property plainly, and none counts where it may be left early, where
/// targets are added after it, or where the property is used in another way, before it in the text too. A mere read is
/// such a use: the reader does not tell one from a change.
@Test(arguments: [
  ("", "for t in package.targets { t.plugins = lint }", "Site applied, set"),
  (
    "",
    "for t in package.targets { t.plugins = lint }\npackage.targets.append(.target(name: \"Page\"))",
    "Site plugins 3 plugins USED, set; Page plugins 3 plugins USED, refused"
  ),
  (
    "", "for t in package.targets { if ci { continue }; t.plugins = lint }",
    "Site plugins 3 plugins USED, set"
  ),
  (
    "func strip() { for t in package.targets { t.plugins = [] } }\n",
    "for t in package.targets { t.plugins = lint }\nif ci { strip() }",
    "Site plugins 2 plugins USED, set"
  ),
  (
    "", "for t in package.targets where t.type == .test && ci { t.plugins = lint }",
    "Site plugins 3 plugins USED, set"
  ),
  (
    "", "for t in package.targets where t.type == .test || ci { t.plugins = lint }",
    "Site plugins 3 plugins USED, set"
  ),
  (
    "", "for t in package.targets where t.plugins == nil { print(t.name) }",
    "Site plugins 3 plugins USED, set"
  ),
  (
    "", "for t in package.targets { t.plugins = (t.plugins ?? []) + lint }",
    "Site applied, set"
  ),
  (
    "", "for t in package.targets { t.swiftSettings?.append(.treatAllWarnings(as: .warning)) }",
    "Site omitted, settings 3 swiftSettings USED"
  ),
  (
    "", "for t in package.targets { t.swiftSettings?.append(.define(\"A\")) }",
    "Site omitted, settings 3 swiftSettings USED"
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

/// A function that is given a target may make another of it, with other lists.
@Test func aTargetMadeOfAnotherIsNotFollowed() {
  let text =
    "func linted(_ t: Target) -> Target { .target(name: t.name, swiftSettings: strict, plugins: lint) }\nlet package = Package(name: \"site\", targets: [linted(.target(name: \"Site\", path: \"S\"))])"
  #expect(
    answers(text) == [
      "- its name is no literal the reader follows", "Site plugins 3 DONE, settings 3 DONE",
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

/// A manifest is read in a time that grows as its length does: many items of a list that each call a setting, and
/// many targets.
@Test(
  arguments: [
    { count in
      "let package = Package(targets: [.target(name: \"Site\", swiftSettings: ["
        + String(repeating: ".define(\"A\"), ", count: count) + "])])"
    },
    { count in
      "let package = Package(targets: [.target(name: \"Site\"), "
        + (0..<count).map { ".target(name: \"T\($0)\", plugins: lint, swiftSettings: strict), " }
        .joined() + "])\nfor t in package.targets { t.swiftSettings = strict }"
    },
  ] as [@Sendable (Int) -> String])
func aManifestIsReadInTheTimeItsLengthTakes(text: @Sendable (Int) -> String) {
  let growth = Growth(
    from: 200, of: { manifest(text($0)) },
    walk: { _ = warningsAsErrors(manifest: $0, target: "Site") })
  #expect(growth.isLinear, "\(growth)")
}

/// What is read once for each bracket or constant it is named through is not read twice for each: read so, twenty deep
/// would take a million readings.
@Test func aListThatIsNamedThroughManyIsReadOnce() {
  let coalesced = String(repeating: "(", count: 20) + "x" + String(repeating: " ?? [])", count: 20)
  let circle = (0..<20).map { name in
    "let c\(name) = " + (0..<20).map { "c\($0)" }.joined(separator: " + ")
  }.joined(separator: "\n")
  let doubled =
    "let d0: [SwiftSetting] = []\n"
    + (1...20).map { "let d\($0) = d\($0 - 1) + d\($0 - 1)" }.joined(separator: "\n")
  let read = { (before: String, settings: String) in
    let site = site.replacing("SETTINGS", with: settings).replacing("PLUGINS", with: "lint")
    return answers(before + "\n" + site)
  }
  #expect(read("", coalesced) == ["Site applied, settings 3 what x gives"])
  #expect(read(circle, "c0") == ["Site applied, settings 2 c0 is declared without a value"])
  #expect(read(doubled, "d20") == ["Site applied, refused"])
}

/// A manifest of many targets, and one that nests without end, are read on the stack a run has.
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
