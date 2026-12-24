// swift-tools-version: 6.2
import PackageDescription

// Decision 54: every check the compiler has that no target needs to be without.
let strict: [SwiftSetting] = [
  .treatAllWarnings(as: .error), .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .strictMemorySafety(),
]
// Decision 35: the compiler requires each public type of a target another package may take, one a library product names
// or one of these depends on, to say whether it is Sendable.
let library = strict + [.treatWarning("ExplicitSendable", as: .error)]
// Decision 40's backstop: an expression whose type check takes over 500 ms is an error. Time varies with the machine's
// load, so this catches only what the body size rule misses by an order of magnitude; it stays on the targets no
// product holds, as a package that depends on this one by URL refuses unsafe flags in what it builds. It is here, not
// in the scripts, so every build has one set of flags and none rebuilds another's.
let gated = strict + [.unsafeFlags(["-Xfrontend", "-warn-long-expression-type-checking=500"])]

let package = Package(
  name: "TypedHTML",
  // The lowest that has Synchronization's Mutex (DESIGN.md decision 64).
  platforms: [.macOS(.v15)],
  products: [
    .library(name: "TypedHTML", targets: ["TypedHTML"]),
    // Decision 35's rules, which a consumer's tests apply to its own library, and the lexer they share.
    .library(name: "SourceRules", targets: ["SourceRules"]),
    .executable(name: "typedhtml-lint", targets: ["typedhtml-lint"]),
    .plugin(name: "TypedHTMLLint", targets: ["TypedHTMLLint"]),
  ],
  targets: [
    // The attribute-name rules and their texts, which TypedHTML's refusals and typedhtml-lint's literal refusals both
    // call, so the plugin builds them without the library (DESIGN.md decision 40). The standard library alone.
    .target(name: "AttributeRules", swiftSettings: library),
    .target(name: "TypedHTML", dependencies: ["AttributeRules"], swiftSettings: library),
    .executableTarget(
      name: "generate", dependencies: ["SourceRules", "AttributeRules"], swiftSettings: gated),
    .target(name: "SourceRules", dependencies: ["AttributeRules"], swiftSettings: library),
    .executableTarget(name: "typedhtml-lint", dependencies: ["SourceRules"], swiftSettings: strict),
    .plugin(name: "TypedHTMLLint", capability: .buildTool(), dependencies: ["typedhtml-lint"]),
    .testTarget(name: "AcceptanceTests", dependencies: ["TypedHTML"], swiftSettings: gated),
    .testTarget(name: "GenerateTests", dependencies: ["generate"], swiftSettings: gated),
    // TypedHTML: a name the lint refuses in a literal is refused by check() with the same text; AttributeRules:
    // the htmx names it refuses are those Hx writes; typedhtml-lint: ToolTests run it, as it is built.
    .testTarget(
      name: "SourceRulesTests",
      dependencies: ["SourceRules", "TypedHTML", "AttributeRules", "typedhtml-lint"],
      swiftSettings: gated),
  ]
)
