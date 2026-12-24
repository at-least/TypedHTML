import Foundation
import SourceRules
import Testing

// Decision 46.

private let refusal =
  "target Site must build with warnings as errors (swiftSettings: [.treatAllWarnings(as: .error)]): some of TypedHTML's refusals (a Words in a String interpolation) are only warnings"

private func manifest(_ settings: String, before: String = "") -> String {
  """
  // swift-tools-version: 6.2
  import PackageDescription
  \(before)
  let package = Package(
    name: "site",
    targets: [
      .target(name: "Kit"),
      .target(
        name: "Site", dependencies: ["Kit"]\(settings)),
    ]
  )
  """
}

@Test(arguments: [
  (", swiftSettings: [.treatAllWarnings(as: .error)]", ""),
  (
    ", swiftSettings: library",
    "let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]\nlet library = strict + [.treatWarning(\"ExplicitSendable\", as: .error)]"
  ),
  (", swiftSettings: [.treatWarning(\"DeprecatedDeclaration\", as: .error)]", ""),
  (", swiftSettings: [.unsafeFlags([\"-warnings-as-errors\"])]", ""),
  (
    ", swiftSettings: Settings.strict",
    "enum Settings { static let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)] }"
  ),
])
func aTargetBuildingWithWarningsAsErrorsPasses(settings: String, before: String) {
  #expect(
    warningsAsErrors(manifest: manifest(settings, before: before), target: "Site") == .set)
}

@Test(arguments: [
  "",
  ", swiftSettings: [.treatAllWarnings(as: .warning)]",
  ", swiftSettings: [.treatWarning(\"ExplicitSendable\", as: .error)]",
  ", swiftSettings: [.unsafeFlags([\"-warnings-as-errors\"], .when(configuration: .debug))]",
  ", swiftSettings: [.treatAllWarnings(as: .error, .when(platforms: [.macOS]))]",
  ", swiftSettings: [.treatAllWarnings(as: .error), .treatWarning(\"DeprecatedDeclaration\", as: .warning)]",
  ", swiftSettings: [.treatAllWarnings(as: .error), .treatAllWarnings(as: .warning)]",
  ", swiftSettings: [.treatAllWarnings(as: .warning), .treatAllWarnings(as: .error)]",
  ", swiftSettings: settings()",
])
func aTargetBuildingWithoutWarningsAsErrorsIsRefusedAtItsName(settings: String) {
  #expect(
    warningsAsErrors(manifest: manifest(settings), target: "Site")
      == .refused(line: 9, text: refusal))
}

/// A setting that some builds are without is refused as one under `.when` is, and one that each branch gives passes.
@Test(arguments: [
  ("ci ? [ERROR] : []", false),
  ("[.define(\"A\")] + (ci ? [] : [ERROR])", false),
  ("chosen", false),
  ("added", false),
  ("[ERROR].filter { _ in ci }", false),
  ("ci ? [ERROR] : [.define(\"A\"), ERROR]", true),
  ("[ERROR] + (ci ? [.define(\"A\")] : [])", true),
  ("[ERROR] + more()", true),
])
func aSettingInOneBranchOfAChoiceIsRefused(settings: String, passes: Bool) {
  let text = manifest(
    ", swiftSettings: \(settings)",
    before: """
      let chosen: [SwiftSetting] = ci ? [ERROR] : []
      var added: [SwiftSetting] = []; if ci { added += [ERROR] }
      """
  ).replacingOccurrences(of: "ERROR", with: ".treatAllWarnings(as: .error)")
  let said =
    refusal
    + "; its swiftSettings: hold that setting in one branch of a choice alone, or in what a call or a closure is given: write it where every build has it"
  #expect(
    warningsAsErrors(manifest: text, target: "Site")
      == (passes ? .set : .refused(line: 10, text: said)))
}

/// Another target's settings, declared before the target or after it, are not the target's.
@Test(arguments: [
  ("", ".target(name: \"Kit\", swiftSettings: [.treatAllWarnings(as: .error)])"),
  (
    "), .target(name: \"Late\", swiftSettings: [.treatAllWarnings(as: .error)]",
    ".target(name: \"Kit\")"
  ),
])
func anotherTargetsSettingsDoNotCount(settings: String, kit: String) {
  let text = manifest(settings).replacingOccurrences(of: ".target(name: \"Kit\")", with: kit)
  #expect(warningsAsErrors(manifest: text, target: "Site") == .refused(line: 9, text: refusal))
}

/// The package's own `name:` is not the target's, whatever it is.
@Test func aPackageNamedAsTheTargetIsNotItsDeclaration() {
  let text = manifest(", swiftSettings: [.treatAllWarnings(as: .error)]").replacingOccurrences(
    of: "name: \"site\"", with: "name: \"Site\"")
  #expect(warningsAsErrors(manifest: text, target: "Site") == .set)
}

/// A constant the settings name is read to the end of its own statement, not into the next one's.
@Test func aSettingsConstantIsReadToItsStatementsEnd() {
  let text = manifest(
    ", swiftSettings: strict",
    before:
      "let strict: [SwiftSetting] = []\nlet other: [SwiftSetting] = [.treatAllWarnings(as: .error)]"
  )
  #expect(warningsAsErrors(manifest: text, target: "Site") == .refused(line: 10, text: refusal))
}

/// A constant is read where it stands, inside a call too.
@Test func aConstantInsideASettingIsRead() {
  let text = manifest(
    ", swiftSettings: [.unsafeFlags(flags)]", before: "let flags = [\"-warnings-as-errors\"]")
  #expect(warningsAsErrors(manifest: text, target: "Site") == .set)
}

@Test func anAssignmentOverEveryTargetPasses() {
  let text =
    manifest("")
    + "\nfor target in package.targets {\n  target.swiftSettings = (target.swiftSettings ?? []) + [.treatAllWarnings(as: .error)]\n}\n"
  #expect(warningsAsErrors(manifest: text, target: "Site") == .set)
}

@Test func anAssignmentAfterPluginsInTheSameLoopPasses() {
  let text =
    manifest("")
    + "\nfor target in package.targets {\n  target.plugins = (target.plugins ?? []) + [.plugin(name: \"TypedHTMLLint\", package: \"typed-html\")]\n  target.swiftSettings = (target.swiftSettings ?? []) + [.treatAllWarnings(as: .error)]\n}\n"
  #expect(warningsAsErrors(manifest: text, target: "Site") == .set)
}

@Test func aLoopWithAWhereClauseCoversMatchingTargetsOnly() {
  let text =
    manifest("")
    + "\nfor target in package.targets where target.type != .test {\n  target.swiftSettings = [.treatAllWarnings(as: .error)]\n}\n"
  #expect(warningsAsErrors(manifest: text, target: "Site") == .set)
  let withTest = text.replacingOccurrences(
    of: ".target(\n      name: \"Site\"", with: ".testTarget(\n      name: \"Site\"")
  #expect(warningsAsErrors(manifest: withTest, target: "Site") == .refused(line: 9, text: refusal))
}

@Test func aTargetNamedByAConstantIsRead() {
  let text = manifest(
    ", swiftSettings: [.treatAllWarnings(as: .error)]", before: "let site = \"Site\""
  ).replacingOccurrences(of: "name: \"Site\"", with: "name: site")
  #expect(warningsAsErrors(manifest: text, target: "Site") == .set)
}

@Test func aTargetDowngradingWarningsIsNotSavedByALoop() {
  let text =
    manifest(", swiftSettings: [.treatAllWarnings(as: .warning)]")
    + "\nfor target in package.targets {\n  target.swiftSettings = [.treatAllWarnings(as: .error)]\n}\n"
  #expect(warningsAsErrors(manifest: text, target: "Site") == .refused(line: 9, text: refusal))
}

/// A loop whose `where` excludes the target, whose body holds an `if`, or over another list does not count.
@Test(arguments: [
  "for target in package.targets where target.name == \"Kit\" {\n  target.swiftSettings = [.treatAllWarnings(as: .error)]\n}",
  "for target in package.targets {\n  if target.name == \"Kit\" { target.swiftSettings = [.treatAllWarnings(as: .error)] }\n}",
  "for target in other.targets {\n  target.swiftSettings = [.treatAllWarnings(as: .error)]\n}",
])
func aLoopOverSomeTargetsDoesNotCount(loop: String) {
  #expect(
    warningsAsErrors(manifest: manifest("") + "\n" + loop + "\n", target: "Site")
      == .refused(line: 9, text: refusal))
}

@Test func aDependencyNamedByTargetIsNotItsDeclaration() {
  let text = manifest(", swiftSettings: [.treatAllWarnings(as: .error)]").replacingOccurrences(
    of: ".target(name: \"Kit\")",
    with: ".target(name: \"Kit\", dependencies: [.target(name: \"Site\")])")
  #expect(warningsAsErrors(manifest: text, target: "Site") == .set)
}

@Test func thisPackagesLibraryBuildsWithWarningsAsErrors() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  let text = try String(contentsOf: root.appending(path: "Package.swift"), encoding: .utf8)
  for target in ["TypedHTML", "SourceRules", "typedhtml-lint", "AcceptanceTests"] {
    #expect(warningsAsErrors(manifest: text, target: target) == .set, "\(target)")
  }
}

@Test func lintRefusesTheTargetAtTheManifestsLine() {
  let target = LintTarget(
    name: "Site", manifest: (path: "/p/Package.swift", text: manifest("")), config: .empty,
    usingTypedHTML: ["Site"])
  let result = lint(
    [(path: "/p/Sources/Site/Page.swift", text: "func page() {}\n")], partSources: [],
    printsCounts: false, target: target)
  #expect(result.findings == ["/p/Package.swift:9: error: " + refusal])
}

/// A target declared other than as `.target(name: "<target>"` is let pass, and the summary says its settings went
/// unread.
@Test func aPassingRunSaysWhenItCouldNotReadTheTargetsSettings() {
  let unread = lint(
    [(path: "/p/Sources/Site/Page.swift", text: "func page() {}\n")], partSources: [],
    printsCounts: false,
    target: LintTarget(
      name: "Site",
      manifest: (
        path: "/p/Package.swift",
        text: manifest("").replacingOccurrences(of: "name: \"Site\"", with: "name: siteName")
      ), config: .empty, usingTypedHTML: ["Site"]))
  #expect(
    unread.output == [
      "typedhtml-lint: 1 files, largest body none, limit 100; 1 targets not judged (/p/Package.swift:9: its name: is no literal the reader follows); under a name: that is not read the manifest declares Site; target Site's settings not read (/p/Package.swift): the manifest declares it other than as .target(name: \"Site\", …)"
    ])
}

@Test func aManifestWithoutItsTargetIsAUsageError() {
  #expect(throws: LintUsageError.commandLine("--manifest and --target go together: give both")) {
    try LintArguments(["--manifest", "Package.swift", "."])
  }
  #expect(throws: LintUsageError.commandLine("--manifest and --target go together: give both")) {
    try LintArguments(["--target", "Site", "."])
  }
}

/// A loop's `<t>.swiftSettings =` replaces the target's own, unless it adds to `<t>.swiftSettings`.
@Test func aLoopReplacingTheTargetsSettingsDecides() {
  let own = manifest(", swiftSettings: [.treatAllWarnings(as: .error)]")
  let replaced = own + "\nfor target in package.targets {\n  target.swiftSettings = []\n}\n"
  #expect(warningsAsErrors(manifest: replaced, target: "Site") == .refused(line: 9, text: refusal))
  let added =
    own
    + "\nfor target in package.targets {\n  target.swiftSettings = (target.swiftSettings ?? []) + []\n}\n"
  #expect(warningsAsErrors(manifest: added, target: "Site") == .set)
}

/// What a loop assigns ends with its statement: a setting on a later line is another statement's.
@Test func aLoopsAssignmentEndsWithItsStatement() {
  let text =
    manifest("")
    + "\nfor target in package.targets {\n  target.swiftSettings = []\n  target.cSettings = [.treatAllWarnings(as: .error)]\n}\n"
  #expect(warningsAsErrors(manifest: text, target: "Site") == .refused(line: 9, text: refusal))
}

@Test func aForEachOverTheTargetsIsNotFollowed() {
  let text =
    manifest("")
    + "\npackage.targets.forEach {\n  $0.swiftSettings = [.treatAllWarnings(as: .error)]\n}\n"
  #expect(warningsAsErrors(manifest: text, target: "Site") == .refused(line: 9, text: refusal))
}

@Test func aTargetUnderIfIsNotRead() {
  let text = manifest("").replacingOccurrences(
    of: "    .target(\n      name: \"Site\"",
    with: "    #if os(Linux)\n    .target(\n      name: \"Site\""
  ).replacingOccurrences(of: "\n  ]\n)", with: "\n    #endif\n  ]\n)")
  #expect(warningsAsErrors(manifest: text, target: "Site") == .unread("it is declared under #if"))
}

/// A loop the reader does not follow that changes swiftSettings may undo the target's own: its settings are not read.
@Test(arguments: [
  "package.targets.forEach {\n  $0.swiftSettings = []\n}",
  "for target in package.targets {\n  if target.name == \"Site\" { target.swiftSettings = [] }\n}",
])
func anUnfollowedLoopChangingSwiftSettingsLeavesTheTargetUnread(loop: String) {
  let text = manifest(", swiftSettings: [.treatAllWarnings(as: .error)]") + "\n" + loop + "\n"
  #expect(
    warningsAsErrors(manifest: text, target: "Site")
      == .unread(
        "a loop over package.targets changes its swiftSettings in a way the reader does not follow")
  )
}

/// A loop whose `where` leaves the target out changes nothing of it.
@Test func aLoopLeavingTheTargetOutKeepsItsSettings() {
  let text =
    manifest(", swiftSettings: [.treatAllWarnings(as: .error)]")
    + "\nfor target in package.targets where target.name == \"Kit\" {\n  if true { target.swiftSettings = [] }\n}\n"
  #expect(warningsAsErrors(manifest: text, target: "Site") == .set)
}

@Test(arguments: [
  ", swiftSettings: [.treatAllWarnings(as: .error), .treatAllWarnings(as: .warning, .when(configuration: .debug))]",
  ", swiftSettings: [.treatAllWarnings(as: .error), .treatWarning(\"DeprecatedDeclaration\", as: .warning, .when(configuration: .debug))]",
])
func aConditionalWarningDowngradeIsRefused(settings: String) {
  #expect(
    warningsAsErrors(manifest: manifest(settings), target: "Site")
      == .refused(line: 9, text: refusal))
}

@Test func aSettingsConstantStopsBeforeANonKeywordDeclaration() {
  let text = manifest(
    ", swiftSettings: common",
    before: """
      let common: [SwiftSetting] = []
      enum Other {
        static let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
      }
      """
  )
  #expect(warningsAsErrors(manifest: text, target: "Site") == .refused(line: 12, text: refusal))
}

@Test(arguments: [
  "#if os(macOS)\nfor target in package.targets {\n  target.swiftSettings = [.treatAllWarnings(as: .error)]\n}\n#endif",
  "for target in package.targets {\n  #if os(macOS)\n  target.swiftSettings = [.treatAllWarnings(as: .error)]\n  #endif\n}",
])
func aLoopUnderIfDoesNotSetWarningsAsErrors(loop: String) {
  #expect(
    warningsAsErrors(manifest: manifest("") + "\n" + loop + "\n", target: "Site")
      == .refused(line: 9, text: refusal))
}

/// Every prefix of a manifest, cut anywhere, is read without trapping, as a source is: the compiler, not the lint, says
/// that a manifest is no Swift.
@Test func everyPrefixOfAManifestIsRead() {
  let text = """
    let package = Package(targets: [.target(name: "Site", plugins: lint)])
    for t in package.targets where t.type != .test { t.plugins = lint }
    package.targets.forEach { $0.swiftSettings = strict }
    """
  for end in text.indices {
    let cut = String(text[..<end])
    _ = manifestTargets(cut)
    _ = warningsAsErrors(manifest: cut, target: "Site")
  }
}
