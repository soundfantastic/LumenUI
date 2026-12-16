// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "LumenUI",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "LumenUI", targets: ["LumenUI"])
    ],
    targets: [
        .target(
            name: "LumenUIShaderTypes",
            path: "Sources/LumenUIShaderTypes"
        ),
        .target(
            name: "LumenUI",
            dependencies: ["LumenUIShaderTypes"],
            path: "Sources/LumenUI",
            resources: [
                .process("Shaders")
            ]
        ),
        .testTarget(
            name: "LumenUITests",
            dependencies: ["LumenUI", "LumenUIShaderTypes"],
            path: "Tests/LumenUITests",
            exclude: ["__Snapshots__"],
            swiftSettings: [
                // The tests drive views from XCTest, which is not main-actor aware yet.
                .swiftLanguageMode(.v5)
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
