// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FantasticAudioCompressor",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "FantasticAudioCompressor", path: "Sources/FantasticAudioCompressor")
    ]
)
