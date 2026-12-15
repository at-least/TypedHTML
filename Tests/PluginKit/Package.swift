// swift-tools-version: 6.2
import PackageDescription

// Decision 60: a kit with a lint plugin of its own, declared in its typedhtml-kit.txt.
let package = Package(
  name: "plugin-kit",
  platforms: [.macOS(.v15)],
  products: [
    .library(name: "Cards", targets: ["Cards"]),
    .plugin(name: "CardLint", targets: ["CardLint"]),
  ],
  targets: [
    .target(
      name: "Cards",
      swiftSettings: [
        .treatAllWarnings(as: .error), .treatWarning("ExplicitSendable", as: .error),
      ]),
    .plugin(name: "CardLint", capability: .buildTool()),
  ]
)
