// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "cuit",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "cuit", targets: ["Cuit"]),
        .executable(name: "cuit-test", targets: ["CuitTests"]),
        .library(name: "CuitCore", targets: ["CuitCore"])
    ],
    targets: [
        .target(
            name: "CuitCore",
            path: "Sources/CuitCore"
        ),
        .executableTarget(
            name: "Cuit",
            dependencies: ["CuitCore"],
            path: "Sources/Cuit",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "CuitTests",
            dependencies: ["CuitCore"],
            path: "Tests/CuitTests"
        )
    ]
)
