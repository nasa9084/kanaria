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
        // ZenzInfer with a small C interface, published by .github/workflows/zenz.yml.
        // After changing zenz/, take the new url and checksum from the summary of the workflow run on main
        .binaryTarget(
            name: "KanariaZenz",
            url: "https://github.com/nasa9084/kanaria/releases/download/zenz-950bda5-e5257dbb/KanariaZenz.xcframework.zip",
            checksum: "3a913b27c47fe954329e4e8fa40052a43207ff910ca77293907a732b0a02085b"
        ),
    ]
)
