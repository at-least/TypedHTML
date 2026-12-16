// swift-tools-version: 6.2
// A program that imports TypedHTML alone, which scripts/link.sh links (decision 13). Its own package, as a test target
// links Foundation through Testing, and with it every C library TypedHTML could lack.
import PackageDescription

let package = Package(
  name: "link-fixture",
  platforms: [.macOS(.v15)],
  dependencies: [.package(name: "TypedHTML", path: "../..")],
  targets: [
    .executableTarget(
      name: "Page", dependencies: [.product(name: "TypedHTML", package: "TypedHTML")],
      swiftSettings: [
        .treatAllWarnings(as: .error), .enableUpcomingFeature("ExistentialAny"),
        .enableUpcomingFeature("MemberImportVisibility"),
        .enableUpcomingFeature("InternalImportsByDefault"),
        .strictMemorySafety(),
      ])
  ])
