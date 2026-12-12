// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "CategoryMac",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "CategoryMac",
            path: "Sources/CategoryMac"
        )
    ]
)
