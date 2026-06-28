// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "Swustand",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .tvOS(.v17),
        .watchOS(.v10),
    ],
    products: [
        .library(
            name: "Swustand",
            targets: ["Swustand"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "509.0.0"..<"700.0.0"),
    ],
    targets: [
        // Macro implementation (compiler plugin).
        .macro(
            name: "SwustandMacros",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        // Public runtime + macro declarations.
        .target(
            name: "Swustand",
            dependencies: ["SwustandMacros"]
        ),
        // Macro-expansion tests.
        .testTarget(
            name: "SwustandMacrosTests",
            dependencies: [
                "SwustandMacros",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
            ]
        ),
        // Behavioral / usage tests.
        .testTarget(
            name: "SwustandTests",
            dependencies: ["Swustand"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
