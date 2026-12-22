// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CursorPulse",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "CursorPulseCore",
            targets: ["CursorPulseCore"]
        ),
        .executable(
            name: "CursorPulse",
            targets: ["CursorPulse"]
        )
    ],
    targets: [
        .target(
            name: "CursorPulseCore",
            path: "Sources/CursorPulseCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .executableTarget(
            name: "CursorPulse",
            dependencies: ["CursorPulseCore"],
            path: "Sources/CursorPulse",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "CursorPulseTests",
            dependencies: ["CursorPulseCore"],
            path: "Tests/CursorPulseTests"
        )
    ]
)
