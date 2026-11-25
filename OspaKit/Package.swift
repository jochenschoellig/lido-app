// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "OspaKit",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "OspaKit", targets: ["OspaKit"])
    ],
    targets: [
        .target(name: "OspaKit"),
        .testTarget(
            name: "OspaKitTests",
            dependencies: ["OspaKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
