// swift-tools-version: 6.4
import PackageDescription

let warnings: [SwiftSetting] =
  Context.environment["NEARBY_STRICT"] == "1" ? [.treatAllWarnings(as: .error)] : []

let package = Package(
  name: "NearbyScreens",
  platforms: [.macOS(.v15), .iOS(.v18)],
  products: [.library(name: "NearbyScreens", targets: ["NearbyScreens"])],
  dependencies: [
    .package(url: "https://github.com/meech-ward/AsyncCoreBluetooth.git", from: "2.0.0"),
    .package(url: "https://github.com/might-fail/swift-might-fail.git", from: "0.3.0"),
  ],
  targets: [
    .executableTarget(
      name: "NearbyAppCheck",
      dependencies: ["NearbyScreens"],
      path: "Sources/NearbyExample",
      swiftSettings: [
        .defaultIsolation(MainActor.self), .enableUpcomingFeature("ApproachableConcurrency"),
        .enableUpcomingFeature("MemberImportVisibility"),
      ] + warnings
    ),
    .testTarget(
      name: "NearbyScreensTests",
      dependencies: [
        "NearbyScreens", .product(name: "AsyncCoreBluetooth", package: "AsyncCoreBluetooth"),
      ],
      swiftSettings: [
        .enableUpcomingFeature("ApproachableConcurrency"), .enableUpcomingFeature("MemberImportVisibility"),
      ] + warnings
    ),
    .target(
      name: "NearbyScreens",
      dependencies: [
        .product(name: "AsyncCoreBluetooth", package: "AsyncCoreBluetooth"),
        .product(name: "MightFail", package: "swift-might-fail"),
      ],
      swiftSettings: [
        .defaultIsolation(MainActor.self), .enableUpcomingFeature("ApproachableConcurrency"),
        .enableUpcomingFeature("MemberImportVisibility"),
      ] + warnings
    ),
  ]
)
