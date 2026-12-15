// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClipShadows",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "ClipShadows", targets: ["ClipShadows"])
    ],
    targets: [
        .executableTarget(
            name: "ClipShadows",
            path: "Sources/ClipShadows"
        ),
        .testTarget(
            name: "ClipShadowsTests",
            dependencies: ["ClipShadows"],
            path: "tests"
        )
    ]
)
