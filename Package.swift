// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "HerdrFloat",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "HerdrFloatCore"),
        .executableTarget(name: "HerdrFloat", dependencies: ["HerdrFloatCore"]),
        .testTarget(
            name: "HerdrFloatCoreTests",
            dependencies: ["HerdrFloatCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
