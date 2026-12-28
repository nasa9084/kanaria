// swift-tools-version: 6.0
// Kanaria for the Mac: an input method on InputMethodKit, converting with Syrinx.
// Everything but the input method itself also builds and is tested on Linux
import PackageDescription

var targets: [Target] = [
    // What the keys do: romaji, the text being typed, converting phrase by phrase. Knows neither the Mac nor the engine
    .target(name: "Composition", dependencies: [.product(name: "Romaji", package: "Romaji")]),
    .target(
        name: "SyrinxConversion",
        dependencies: ["Composition", .product(name: "Conversion", package: "Conversion"), .product(name: "Syrinx", package: "syrinx")]),
    .testTarget(name: "CompositionTests", dependencies: ["Composition", .product(name: "Romaji", package: "Romaji")]),
    .testTarget(name: "SyrinxConversionTests", dependencies: ["SyrinxConversion"]),
]
#if os(macOS)
// Types with the installed input method (scripts/check-typing.sh)
targets.append(.executableTarget(name: "TypingCheck", path: "Tests/TypingCheck", swiftSettings: [.swiftLanguageMode(.v5)]))
targets.append(
    .executableTarget(
        name: "KanariaInputMethod",
        dependencies: ["Composition", "SyrinxConversion", .product(name: "Conversion", package: "Conversion")],
        // InputMethodKit is not annotated for concurrency. It calls on the main thread
        swiftSettings: [.swiftLanguageMode(.v5)]))
#endif

let package = Package(
    name: "KanariaMac",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../Packages/Conversion"),
        .package(path: "../Packages/Romaji"),
        // The dictionary (scripts/build-app.sh) must have the format this revision reads
        .package(url: "https://github.com/nasa9084/syrinx", revision: "ccb075d784fb6b61e3554546ec763942db609a6e"),
    ],
    targets: targets
)
