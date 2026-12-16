// swift-tools-version: 6.2
// What OneGate's `gate` command builds and runs from the root. Its own package, so TypedHTML's resolves neither OneGate
// nor this.
import PackageDescription

let strict: [SwiftSetting] = [
  .treatAllWarnings(as: .error), .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .strictMemorySafety(),
]

let package = Package(
  name: "typedhtml-gate",
  // OneGate's own lowest
  platforms: [.macOS(.v26)],
  dependencies: [.package(url: "https://github.com/at-least/OneGate.git", exact: "0.27.1")],
  targets: [
    .target(
      name: "TypedHTMLGate", dependencies: [.product(name: "OneGate", package: "OneGate")],
      swiftSettings: strict),
    .executableTarget(
      name: "gate", dependencies: ["TypedHTMLGate", .product(name: "OneGate", package: "OneGate")],
      swiftSettings: strict),
    .testTarget(
      name: "TypedHTMLGateTests",
      dependencies: ["TypedHTMLGate", .product(name: "OneGate", package: "OneGate")],
      swiftSettings: strict),
  ])
