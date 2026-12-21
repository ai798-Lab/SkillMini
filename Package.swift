// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "SkillMini",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SkillMiniCore", path: "Sources/SkillMiniCore"),
        .executableTarget(name: "SkillMini", dependencies: ["SkillMiniCore"], path: "Sources/SkillMini"),
        .testTarget(name: "SkillMiniCoreTests", dependencies: ["SkillMiniCore"], path: "Tests/SkillMiniCoreTests")
    ]
)
