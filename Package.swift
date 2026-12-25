// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OpenPortal",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(name: "OpenPortalCore", targets: ["OpenPortalCore"]),
        .executable(name: "OpenPortal", targets: ["OpenPortal"]),
        .executable(name: "OpenPortalCLI", targets: ["OpenPortalCLI"])
    ],
    targets: [
        .target(
            name: "OpenPortalCore",
            path: "Sources/OpenPortalCore"
        ),
        .executableTarget(
            name: "OpenPortal",
            dependencies: ["OpenPortalCore"],
            path: "Sources/OpenPortal"
        ),
        .executableTarget(
            name: "OpenPortalCLI",
            dependencies: ["OpenPortalCore"],
            path: "Sources/OpenPortalCLI"
        ),
        .testTarget(
            name: "OpenPortalCoreTests",
            dependencies: ["OpenPortalCore"],
            path: "Tests/OpenPortalCoreTests"
        )
    ]
)
