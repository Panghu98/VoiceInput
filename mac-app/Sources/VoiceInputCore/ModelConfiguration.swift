import Foundation

public enum ASRModel: String, CaseIterable, Codable, Identifiable, Sendable {
    case qwen3ASRFlashRealtime = "qwen3-asr-flash-realtime"
    case doubaoSeedASRRealtime = "volc.seedasr.sauc.duration"
    case paraformerRealtimeV2 = "paraformer-realtime-v2"
    case funASRRealtime = "fun-asr-realtime"

    public var id: String { rawValue }
    public static let supportedLiveInputCases: [ASRModel] = [
        .qwen3ASRFlashRealtime,
        .doubaoSeedASRRealtime,
    ]

    public var provider: String {
        switch self {
        case .doubaoSeedASRRealtime: "火山引擎豆包语音"
        default: "阿里云百炼"
        }
    }

    public var protocolKind: ASRProtocolKind {
        switch self {
        case .doubaoSeedASRRealtime: .doubaoBigModel
        default: .qwenRealtime
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .doubaoSeedASRRealtime:
            "wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async"
        default:
            "wss://dashscope.aliyuncs.com/api-ws/v1/realtime"
        }
    }

    public var displayName: String {
        switch self {
        case .qwen3ASRFlashRealtime: "千问 3 ASR 实时"
        case .doubaoSeedASRRealtime: "豆包流式语音识别模型 2.0 · 小时版"
        case .paraformerRealtimeV2: "Paraformer Realtime v2"
        case .funASRRealtime: "Fun-ASR 实时"
        }
    }

    public var selectionLabel: String { "\(displayName)（\(rawValue)）" }
}

public enum ASRProtocolKind: String, Codable, Sendable {
    case qwenRealtime
    case doubaoBigModel
}

public enum RewriteModel: String, CaseIterable, Codable, Identifiable, Sendable {
    case doubaoSeed20Mini = "doubao-seed-2-0-mini-260428"
    case qwenPlus = "qwen-plus"
    case qwenFlash = "qwen-flash"

    public var id: String { rawValue }

    public var provider: String {
        switch self {
        case .doubaoSeed20Mini: "火山方舟"
        case .qwenPlus, .qwenFlash: "阿里云百炼"
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .doubaoSeed20Mini: "https://ark.cn-beijing.volces.com/api/v3"
        case .qwenPlus, .qwenFlash: "https://dashscope.aliyuncs.com/compatible-mode/v1"
        }
    }

    public var requestProtocol: RewriteRequestProtocol {
        switch self {
        case .doubaoSeed20Mini: .doubaoChatCompletions
        case .qwenPlus, .qwenFlash: .qwenChatCompletions
        }
    }

    public var displayName: String {
        switch self {
        case .doubaoSeed20Mini: "豆包 Seed 2.0 Mini"
        case .qwenPlus: "千问 Plus"
        case .qwenFlash: "千问 Flash"
        }
    }

    public var selectionLabel: String { "\(displayName)（\(rawValue)）" }
}

public enum RewriteRequestProtocol: Sendable {
    case doubaoChatCompletions
    case qwenChatCompletions
}

public struct ModelConfiguration: Equatable, Sendable {
    public var asr: ASRModel
    public var rewrite: RewriteModel

    public init(asr: ASRModel, rewrite: RewriteModel) {
        self.asr = asr
        self.rewrite = rewrite
    }

    public static let `default` = ModelConfiguration(
        asr: .qwen3ASRFlashRealtime,
        rewrite: .doubaoSeed20Mini
    )
}
