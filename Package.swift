// swift-tools-version: 6.0
// Bucksley: a free, read-only money app for Mac and iPhone.
import PackageDescription

let package = Package(
    name: "Bucksley",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "BucksleyKit", targets: ["BucksleyKit"]),
        .library(name: "BucksleyUI", targets: ["BucksleyUI"])
    ],
    targets: [
        // Models, local store, bank connectors (SimpleFIN, Plaid, FinanceKit, CSV), rules, budgets,
        // recurring detection, Ask Bucksley, iCloud sync and the MCP server.
        .target(name: "BucksleyKit"),
        // The three themes (Afterhours, Evergreen, Almanac), Swift Charts views and shared components.
        .target(name: "BucksleyUI", dependencies: ["BucksleyKit"], resources: [.process("Resources")]),
        .testTarget(name: "BucksleyKitTests", dependencies: ["BucksleyKit"])
    ]
)
