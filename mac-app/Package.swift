// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VoiceInput",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "VoiceInputCore", targets: ["VoiceInputCore"]),
        .executable(name: "VoiceInput", targets: ["VoiceInput"]),
        .executable(name: "VoiceInputUpdater", targets: ["VoiceInputUpdater"]),
        .executable(name: "VoiceInputCoreTests", targets: ["VoiceInputCoreTests"]),
        .executable(name: "VoiceInputRewriteIntegrationTests", targets: ["VoiceInputRewriteIntegrationTests"]),
        .executable(name: "VoiceInputDoubaoASRIntegrationTests", targets: ["VoiceInputDoubaoASRIntegrationTests"]),
    ],
    targets: [
        .target(name: "VoiceInputCore"),
        .target(name: "VoiceInputAudioRing"),
        .executableTarget(name: "VoiceInputUpdater"),
        .executableTarget(
            name: "VoiceInput",
            dependencies: ["VoiceInputCore", "VoiceInputAudioRing"]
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
        .executableTarget(
            name: "VoiceInputDoubaoASRIntegrationTests",
            dependencies: ["VoiceInputCore"],
            path: "Tests/VoiceInputDoubaoASRIntegrationTests"
        ),
    ],
    swiftLanguageModes: [.v5]
)
