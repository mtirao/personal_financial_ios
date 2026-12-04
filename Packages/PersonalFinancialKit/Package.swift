// swift-tools-version: 6.0
import PackageDescription

// UI-free core of the iOS app: BFF client, models and expense math.
// Also builds for macOS so `swift test` runs on the Mac without a simulator.
let package = Package(
    name: "PersonalFinancialKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PersonalFinancialKit", targets: ["PersonalFinancialKit"])
    ],
    targets: [
        .target(name: "PersonalFinancialKit"),
        .testTarget(name: "PersonalFinancialKitTests", dependencies: ["PersonalFinancialKit"]),
    ]
)
