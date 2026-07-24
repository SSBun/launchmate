// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "LaunchMate",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "launchmate", targets: ["LaunchMateCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.2"),
    ],
    targets: [
        .target(
            name: "LaunchMateCore",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .executableTarget(
            name: "LaunchMateCLI",
            dependencies: ["LaunchMateCore"]
        ),
        .testTarget(
            name: "LaunchMateTests",
            dependencies: ["LaunchMateCore"]
        ),
    ]
)
