// swift-tools-version: 5.9
// Scores conversion candidates with zenz, the model that Zenzai uses. Knows nothing about the conversion engine.
import PackageDescription

let package = Package(
    name: "Zenz",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "Zenz", targets: ["Zenz"]),
    ],
    targets: [
        .target(name: "Zenz", dependencies: ["KanariaZenz"]),
        // llama.cpp with a small C interface, published by .github/workflows/zenz.yml.
        // After changing zenz/, take the new url and checksum from the summary of the workflow run on main
        .binaryTarget(
            name: "KanariaZenz",
            url: "https://github.com/nasa9084/kanaria/releases/download/zenz-10131b2-5fdc9f88/KanariaZenz.xcframework.zip",
            checksum: "4f72b6a9d76c3cafc7b4f56717435fe0fd56c22759bd040f2081bb5e62c2a5d3"
        ),
    ]
)
