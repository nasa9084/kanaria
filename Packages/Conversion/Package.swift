// swift-tools-version: 5.9
// What the keyboard and the conversion engines share: the text being typed, a request, a candidate and the engine itself.
// Depends on nothing, so the keyboard does not know the engines' types and the tests run without them (also on Linux)
import PackageDescription

let package = Package(
    name: "Conversion",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "Conversion", targets: ["Conversion"]),
    ],
    targets: [
        .target(name: "Conversion"),
        .testTarget(name: "ConversionTests", dependencies: ["Conversion"]),
    ]
)
