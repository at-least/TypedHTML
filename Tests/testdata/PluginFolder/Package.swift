// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "plugin-folder",
  platforms: [.macOS(.v15)],
  dependencies: [.package(name: "TypedHTML", path: "../../..")],
  targets: [
    .target(
      name: "Site", dependencies: [.product(name: "TypedHTML", package: "TypedHTML")],
      swiftSettings: [.treatAllWarnings(as: .error)],
      plugins: [.plugin(name: "TypedHTMLLint", package: "TypedHTML")])
  ]
)
