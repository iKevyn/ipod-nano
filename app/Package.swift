// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Nano",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(name: "Nano", path: "Sources/Nano")
    ]
)
