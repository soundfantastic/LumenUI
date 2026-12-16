// swift-tools-version:5.9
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
        )
    ]
)
