// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Spoke",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Spoke", path: "Sources/Spoke")
    ]
)
