import Foundation

public enum ASRModel: String, CaseIterable, Codable, Identifiable, Sendable {
    case qwen3ASRFlashRealtime = "qwen3-asr-flash-realtime"
    case paraformerRealtimeV2 = "paraformer-realtime-v2"
    case funASRRealtime = "fun-asr-realtime"

    public var id: String { rawValue }
    public var provider: String { "阿里云百炼" }
    public static let supportedLiveInputCases: [ASRModel] = [.qwen3ASRFlashRealtime]

    public var displayName: String {
        switch self {
        case .qwen3ASRFlashRealtime: "千问 3 ASR 实时"
        case .paraformerRealtimeV2: "Paraformer Realtime v2"
        case .funASRRealtime: "Fun-ASR 实时"
        }
    }
}

public enum RewriteModel: String, CaseIterable, Codable, Identifiable, Sendable {
    case qwenPlus = "qwen-plus"
    case qwenFlash = "qwen-flash"

    public var id: String { rawValue }
    public var provider: String { "阿里云百炼" }

    public var displayName: String {
        switch self {
        case .qwenPlus: "千问 Plus"
        case .qwenFlash: "千问 Flash"
        }
    }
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
        rewrite: .qwenFlash
    )
}
