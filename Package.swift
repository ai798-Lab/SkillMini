// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "SkillMini",
    platforms: [.macOS(.v14)],
    dependencies: [
        // 自动更新（与 TokenMini 同版本）
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.9.4")
    ],
    targets: [
        .target(name: "SkillMiniCore", path: "Sources/SkillMiniCore"),
        .executableTarget(
            name: "SkillMini",
            dependencies: ["SkillMiniCore", .product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/SkillMini",
            // Sparkle.framework 放在 .app/Contents/Frameworks
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "SkillMiniCoreTests", dependencies: ["SkillMiniCore"], path: "Tests/SkillMiniCoreTests")
    ]
)
