import Foundation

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
