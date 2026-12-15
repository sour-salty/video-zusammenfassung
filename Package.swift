// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VideoSummary",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "VideoSummary",
            path: "Sources/VideoSummary"
        )
    ]
)
