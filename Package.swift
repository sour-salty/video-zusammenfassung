// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Vid2MD",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Vid2MD",
            path: "Sources/Vid2MD"
        )
    ]
)
