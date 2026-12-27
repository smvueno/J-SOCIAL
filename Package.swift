// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "JSocial",
    platforms: [
        .macOS("15.6")
    ],
    targets: [
        .executableTarget(
            name: "JSocial",
            path: "Sources/JSocial",
            resources: [
                .copy("Resources/Recipes"),
                .process("Resources/simple-icons-v16-index.json")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "JSocialTests",
            dependencies: ["JSocial"],
            path: "Tests/JSocialTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
    ]
)
