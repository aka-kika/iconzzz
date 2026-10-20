// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GodIconNative",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .executable(name: "iconzzz", targets: ["GodIconNative"])
    ],
    targets: [
        .executableTarget(
            name: "GodIconNative",
            path: "Sources/GodIconNative"
        ),
        // Every test builds its own throwaway library in a temporary folder.
        .testTarget(
            name: "GodIconNativeTests",
            dependencies: ["GodIconNative"],
            path: "Tests/GodIconNativeTests"
        )
    ]
)
