// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HotEdge",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "HotEdge", targets: ["HotEdge"])
    ],
    targets: [
        .target(
            name: "HotEdgeCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "HotEdge",
            dependencies: ["HotEdgeCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "HotEdgeCoreTests",
            dependencies: ["HotEdgeCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
