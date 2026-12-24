// swift-tools-version: 6.2
import PackageDescription

// Decision 47: SwiftPM makes a target of Snippets/Small.swift, which depends on each library product and is written nowhere here.
let package = Package(
  name: "plugin-snippets",
  platforms: [.macOS(.v15)],
  products: [.library(name: "Site", targets: ["Site"])],
  dependencies: [.package(name: "TypedHTML", path: "../../.."), .package(path: "../PluginKit")],
  targets: [
    .target(
      name: "Site",
      dependencies: [
        .product(name: "TypedHTML", package: "TypedHTML"),
        .product(name: "Cards", package: "PluginKit"),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)],
      plugins: [
        .plugin(name: "TypedHTMLLint", package: "TypedHTML"),
        .plugin(name: "CardLint", package: "PluginKit"),
      ])
  ]
)
