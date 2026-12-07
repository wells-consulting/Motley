// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "Motley",
    platforms: [
        .iOS(.v18),
        .watchOS(.v11),
        .tvOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(name: "Motley", targets: ["Motley"]),
    ],
    dependencies: [
        .package(url: "https://github.com/SimplyDanny/SwiftLintPlugins", from: "0.63.0"),
    ],
    targets: [
        .target(
            name: "Motley",
            path: "Sources",
            resources: [
                .process("PrivacyInfo.xcprivacy"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("ExistentialAny"),
            ],
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ],
        ),
        .testTarget(
            name: "Tests",
            dependencies: ["Motley"],
            path: "Tests",
            resources: [
                .copy("Fixtures"),
            ],
        ),
    ],
)
