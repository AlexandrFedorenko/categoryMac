// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "CategoryMac",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "CategoryMac",
            path: "Sources/CategoryMac"
        ),
        .testTarget(
            name: "CategoryMacTests",
            dependencies: ["CategoryMac"],
            path: "Tests/CategoryMacTests"
        ),
    ]
)
