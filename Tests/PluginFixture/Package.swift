// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "plugin-fixture",
  platforms: [.macOS(.v13)],
  dependencies: [.package(name: "TypedHTML", path: "../..")],
  targets: [
    .target(name: "Kit", dependencies: [.product(name: "TypedHTML", package: "TypedHTML")]),
    .target(
      name: "Site",
      dependencies: ["Kit", .product(name: "TypedHTML", package: "TypedHTML")],
      plugins: [.plugin(name: "TypedHTMLLint", package: "TypedHTML")]),
    .target(
      name: "Settled",
      dependencies: [.product(name: "TypedHTML", package: "TypedHTML")],
      swiftSettings: [.treatAllWarnings(as: .error)],
      plugins: [.plugin(name: "TypedHTMLLint", package: "TypedHTML")]),
    .executableTarget(name: "Tool"),
    .executableTarget(
      name: "Generate", dependencies: [.product(name: "TypedHTML", package: "TypedHTML")]),
  ]
)
