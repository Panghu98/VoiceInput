import Foundation

/// One shared clock governs the terminal icon and the complete overlay lifetime.
public enum RecorderFeedbackTiming {
    public static let totalDuration: Duration = .milliseconds(500)
    public static let totalSeconds = 0.500
    private static let motionTimeScale = totalSeconds / 0.300
    public static let fadeStartSeconds = 0.220 * motionTimeScale
    public static let contractionSeconds = 0.220
    public static let recordingFadeSeconds = 0.070

    public static func frame(elapsedSeconds: Double, cancelled: Bool, reduceMotion: Bool) -> RecorderFeedbackFrame {
        let elapsed = max(0, elapsedSeconds)
        guard !reduceMotion else {
            return RecorderFeedbackFrame(opacity: elapsed < totalSeconds ? 1 : 0,
                                         iconScale: 1, glyphProgress: 1, glyphOpacity: 1,
                                         ringScale: 1, ringOpacity: 0)
        }
        // Stretch the established icon curve; first-frame feedback stays immediate.
        let motionElapsed = elapsed / motionTimeScale
        let scale: Double
        if cancelled {
            scale = motionElapsed < 0.070
                ? 1.06 - 0.18 * ease(motionElapsed / 0.070)
                : 0.88 + 0.12 * ease((motionElapsed - 0.070) / 0.110)
        } else {
            scale = motionElapsed < 0.100
                ? 0.76 + 0.34 * ease(motionElapsed / 0.100)
                : 1.10 - 0.10 * ease((motionElapsed - 0.100) / 0.080)
        }
        return RecorderFeedbackFrame(
            opacity: elapsed >= totalSeconds ? 0 : 1 - clamp((elapsed - fadeStartSeconds) / (totalSeconds - fadeStartSeconds)),
            iconScale: scale,
            glyphProgress: cancelled ? 1 : clamp(motionElapsed / 0.110),
            glyphOpacity: cancelled ? max(0.25, clamp(motionElapsed / 0.060)) : 1,
            ringScale: 1 + 0.45 * clamp(motionElapsed / 0.220),
            ringOpacity: cancelled ? 0 : 0.4 * (1 - clamp(motionElapsed / 0.220))
        )
    }

    private static func clamp(_ value: Double) -> Double { max(0, min(1, value)) }
    private static func ease(_ value: Double) -> Double { 1 - pow(1 - clamp(value), 3) }
}

public struct RecorderFeedbackFrame: Equatable, Sendable {
    public let opacity: Double
    public let iconScale: Double
    public let glyphProgress: Double
    public let glyphOpacity: Double
    public let ringScale: Double
    public let ringOpacity: Double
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
        case .completedRewrite, .completedVerbatim: "输入完成"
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
        case .completedRewrite, .completedVerbatim: "输入完成"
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
        }
    }
}
