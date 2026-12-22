// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "plugin-fixture",
  platforms: [.macOS(.v15)],
  dependencies: [.package(name: "TypedHTML", path: "../../.."), .package(path: "../PluginKit")],
  targets: [
    .target(name: "Kit", dependencies: [.product(name: "TypedHTML", package: "TypedHTML")], exclude: ["Excluded.swift"]),
    .target(
      name: "Site",
      dependencies: [
        "Kit", .product(name: "TypedHTML", package: "TypedHTML"),
        .product(name: "Cards", package: "PluginKit"),
      ],
      plugins: [.plugin(name: "TypedHTMLLint", package: "TypedHTML")]),
    .target(
      name: "Settled",
      dependencies: [
        .product(name: "TypedHTML", package: "TypedHTML"),
        .product(name: "Cards", package: "PluginKit"),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)],
      plugins: [
        .plugin(name: "TypedHTMLLint", package: "TypedHTML"),
        .plugin(name: "CardLint", package: "PluginKit"),
      ]),
    .target(
      name: "Styled", dependencies: [.product(name: "TypedHTML", package: "TypedHTML")],
      swiftSettings: [.treatAllWarnings(as: .error)],
      plugins: [.plugin(name: "TypedHTMLLint", package: "TypedHTML")]),
    .executableTarget(name: "Tool"),
    .executableTarget(
      name: "Generate", dependencies: [.product(name: "TypedHTML", package: "TypedHTML")]),
  ]
)
