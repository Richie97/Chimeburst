// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ChimeRules",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "ChimeRules", targets: ["ChimeRules"])],
    targets: [
        .target(name: "ChimeRules"),
        .testTarget(name: "ChimeRulesTests", dependencies: ["ChimeRules"]),
    ]
)
