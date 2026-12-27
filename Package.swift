// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tonkotsu",
    platforms: [
        .macOS(.v26)
    ],
    targets: [
        .executableTarget(
            name: "Tonkotsu",
            path: "Sources/Tonkotsu"
        )
    ]
)
