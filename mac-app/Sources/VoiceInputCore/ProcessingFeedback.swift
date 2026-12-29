import Foundation

/// One shared clock governs the terminal icon and the complete overlay lifetime.
public enum RecorderFeedbackTiming {
    public static let totalDuration: Duration = .milliseconds(500)
    public static let totalSeconds = 0.500
    private static let motionTimeScale = totalSeconds / 0.300
    public static let fadeStartSeconds = 0.220 * motionTimeScale
    public static let contractionSeconds = 0.220
    public static let recordingFadeSeconds = 0.070
    public static let successMorphSeconds = 0.200

    public static func frame(elapsedSeconds: Double, cancelled: Bool, reduceMotion: Bool) -> RecorderFeedbackFrame {
        let elapsed = max(0, elapsedSeconds)
        guard !reduceMotion else {
            return RecorderFeedbackFrame(opacity: elapsed < totalSeconds ? 1 : 0,
                                         iconScale: 1, glyphProgress: 1, glyphOpacity: 1,
                                         ringScale: 1, ringOpacity: 0)
        }
        // Cancellation retains its established curve; success only morphs in place.
        let motionElapsed = elapsed / motionTimeScale
        let scale: Double
        if cancelled {
            scale = motionElapsed < 0.070
                ? 1.06 - 0.18 * ease(motionElapsed / 0.070)
                : 0.88 + 0.12 * ease((motionElapsed - 0.070) / 0.110)
        } else {
            scale = 1
        }
        return RecorderFeedbackFrame(
            opacity: elapsed >= totalSeconds ? 0 : 1 - clamp((elapsed - fadeStartSeconds) / (totalSeconds - fadeStartSeconds)),
            iconScale: scale,
            glyphProgress: cancelled ? 1 : smoothStep(elapsed / successMorphSeconds),
            glyphOpacity: cancelled ? max(0.25, clamp(motionElapsed / 0.060)) : 1,
            ringScale: cancelled ? 1 + 0.45 * clamp(motionElapsed / 0.220) : 1,
            ringOpacity: 0
        )
    }

    private static func clamp(_ value: Double) -> Double { max(0, min(1, value)) }
    private static func ease(_ value: Double) -> Double { 1 - pow(1 - clamp(value), 3) }
    private static func smoothStep(_ value: Double) -> Double {
        let progress = clamp(value)
        return progress * progress * (3 - 2 * progress)
    }
}

public struct RecorderFeedbackFrame: Equatable, Sendable {
    public let opacity: Double
    public let iconScale: Double
    public let glyphProgress: Double
    public let glyphOpacity: Double
    public let ringScale: Double
    public let ringOpacity: Double
}

/// Geometry stays in the same 22pt slot throughout processing and success.
public enum RecorderWorkingGlyph {
    public static let cycleSeconds = 0.900

    public static func activityElapsedSeconds(
        origin: ContinuousClock.Instant,
        sampledAt: ContinuousClock.Instant,
        completionStartedAt: ContinuousClock.Instant?
    ) -> Double {
        let duration = origin.duration(to: completionStartedAt ?? sampledAt).components
        return max(0, Double(duration.seconds) + Double(duration.attoseconds) / 1e18)
    }

    public static func segments(
        activityElapsedSeconds: Double,
        completionProgress: Double,
        reduceMotion: Bool
    ) -> [RecorderGlyphSegment] {
        let progress = max(0, min(1, completionProgress))
        let check: [(x: Double, y: Double)] = [(5.5, 11.5), (9, 15), (13, 11), (17, 7)]
        return (0..<3).map { index in
            let phase = (max(0, activityElapsedSeconds) + Double(index) * 0.300)
                .truncatingRemainder(dividingBy: cycleSeconds) / cycleSeconds
            let scale = reduceMotion ? 0.65 : 0.4 + 0.6 * (1 + sin(phase * 2 * .pi)) / 2
            let x = 7 + Double(index) * 4
            let top = 11 - 4.5 * scale
            let bottom = 11 + 4.5 * scale
            return RecorderGlyphSegment(
                startX: x + (check[index].x - x) * progress,
                startY: top + (check[index].y - top) * progress,
                endX: x + (check[index + 1].x - x) * progress,
                endY: bottom + (check[index + 1].y - bottom) * progress
            )
        }
    }
}

public struct RecorderGlyphSegment: Equatable, Sendable {
    public let startX: Double
    public let startY: Double
    public let endX: Double
    public let endY: Double
}

public enum ProcessingDurationFormatter {
    public static func elapsed(seconds: Double) -> String {
        String(format: "%.1f 秒", max(0, seconds))
    }

    public static func total(seconds: Double) -> String {
        "总耗时 \(elapsed(seconds: seconds))"
    }
}

public enum ProcessingFeedback: Equatable, Sendable {
    case finalizingRecognition
    case rewriting
    case completedRewrite
    case completedVerbatim
    case completedWithOriginal
    case manualPaste

    public var title: String {
        switch self {
        case .finalizingRecognition: "正在处理"
        case .rewriting: "正在改写"
        case .completedRewrite: "已完成"
        case .completedVerbatim: "输入完成"
        case .completedWithOriginal: "已输入原声"
        case .manualPaste: "结果已复制"
        }
    }

    public var detail: String {
        switch self {
        case .finalizingRecognition, .rewriting, .completedRewrite, .completedVerbatim:
            ""
        case .completedWithOriginal: "改写不可用"
        case .manualPaste: "请手动粘贴"
        }
    }

    public var overlayStyle: ProcessingOverlayStyle {
        switch self {
        case .finalizingRecognition, .rewriting: .compactLoading
        case .completedRewrite, .completedVerbatim: .compactSuccess
        case .completedWithOriginal, .manualPaste: .detailed
        }
    }

    public var accessibilityLabel: String {
        switch self {
        case .finalizingRecognition: "正在处理"
        case .rewriting: "正在改写"
        case .completedRewrite: "已完成"
        case .completedVerbatim: "输入完成"
        case .completedWithOriginal: "改写不可用，已输入原声"
        case .manualPaste: "结果已复制，请手动粘贴"
        }
    }

    public var isSuccessful: Bool {
        switch self {
        case .completedRewrite, .completedVerbatim, .completedWithOriginal: true
        case .finalizingRecognition, .rewriting, .manualPaste: false
        }
    }

    public func usesRewriteAnimation(writingMode: WritingMode) -> Bool {
        switch self {
        case .finalizingRecognition: writingMode == .rewrite
        case .rewriting, .completedRewrite: true
        case .completedVerbatim, .completedWithOriginal, .manualPaste: false
        }
    }
}

public enum ProcessingOverlayStyle: Equatable, Sendable {
    case compactLoading
    case compactSuccess
    case detailed
}

public struct ModelAPIKeyHelp: Equatable, Sendable {
    public let url: URL
    public let hoverText: String
    public let accessibilityLabel: String

    public init(url: URL, provider: String, modelDisplayName: String) {
        self.url = url
        hoverText = "前往\(provider)获取当前模型所需的 API Key"
        accessibilityLabel = "获取\(modelDisplayName)所需的 API Key，前往\(provider)"
    }
}

public extension ASRModel {
    var apiKeyHelp: ModelAPIKeyHelp {
        switch self {
        case .doubaoSeedASRRealtime:
            ModelAPIKeyHelp(
                url: URL(string: "https://console.volcengine.com/speech")!,
                provider: "火山引擎豆包语音",
                modelDisplayName: displayName
            )
        default:
            ModelAPIKeyHelp(
                url: URL(string: "https://help.aliyun.com/zh/model-studio/get-api-key/")!,
                provider: "阿里云百炼",
                modelDisplayName: displayName
            )
        }
    }
}

public extension RewriteModel {
    var apiKeyHelp: ModelAPIKeyHelp {
        switch self {
        case .doubaoSeed20Mini:
            ModelAPIKeyHelp(
                url: URL(string: "https://console.volcengine.com/ark/region:ark+cn-beijing/apikey")!,
                provider: "火山方舟",
                modelDisplayName: displayName
            )
        case .qwenPlus, .qwenFlash:
            ModelAPIKeyHelp(
                url: URL(string: "https://help.aliyun.com/zh/model-studio/get-api-key/")!,
                provider: "阿里云百炼",
                modelDisplayName: displayName
            )
        default:
            ModelAPIKeyHelp(
                url: URL(string: "https://platform.openai.com/api-keys")!,
                provider: "OpenAI",
                modelDisplayName: displayName
            )
        }
    }
}
