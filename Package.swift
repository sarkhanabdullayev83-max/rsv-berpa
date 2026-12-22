// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RSVBerpa",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "RSVCore"),
        .executableTarget(name: "RSVBerpa", dependencies: ["RSVCore"]),
        .testTarget(name: "RSVCoreTests", dependencies: ["RSVCore"]),
    ]
)
