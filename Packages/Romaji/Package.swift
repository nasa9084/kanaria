// swift-tools-version: 5.9
// Letters into kana, for the Mac (Mac/) and for QWERTY on the iPhone. Depends on nothing
import PackageDescription

let package = Package(
    name: "Romaji",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "Romaji", targets: ["Romaji"]),
    ],
    targets: [
        .target(name: "Romaji"),
        .testTarget(name: "RomajiTests", dependencies: ["Romaji"]),
    ]
)
