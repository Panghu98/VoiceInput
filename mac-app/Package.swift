// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VoiceInput",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "VoiceInputCore", targets: ["VoiceInputCore"]),
        .executable(name: "VoiceInput", targets: ["VoiceInput"]),
        .executable(name: "VoiceInputCoreTests", targets: ["VoiceInputCoreTests"]),
        .executable(name: "VoiceInputRewriteIntegrationTests", targets: ["VoiceInputRewriteIntegrationTests"]),
    ],
    targets: [
        .target(name: "VoiceInputCore"),
        .executableTarget(
            name: "VoiceInput",
            dependencies: ["VoiceInputCore"]
        ),
        .executableTarget(
            name: "VoiceInputCoreTests",
            dependencies: ["VoiceInputCore"],
            path: "Tests/VoiceInputCoreTests"
        ),
        .executableTarget(
            name: "VoiceInputRewriteIntegrationTests",
            dependencies: ["VoiceInputCore"],
            path: "Tests/VoiceInputRewriteIntegrationTests"
        ),
    ],
    swiftLanguageModes: [.v5]
)
