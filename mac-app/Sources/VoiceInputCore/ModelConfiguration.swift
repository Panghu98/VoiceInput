import Foundation

private func isValidModelCode(_ value: String) -> Bool {
    let code = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return !code.isEmpty && !code.contains(where: \.isWhitespace)
        && !code.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
}

public struct ASRModel: RawRepresentable, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    public let rawValue: String
    public let protocolKind: ASRProtocolKind
    public var id: String { protocolKind.rawValue + ":" + rawValue }

    public init(modelID: String, protocolKind: ASRProtocolKind) {
        rawValue = modelID
        self.protocolKind = protocolKind
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue == rhs.rawValue && lhs.protocolKind == rhs.protocolKind
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(rawValue)
        hasher.combine(protocolKind)
    }

    /// Legacy model strings are only unambiguous for the built-in configurations.
    public init?(rawValue: String) {
        guard let preset = Self.allCases.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = preset
    }

    public static let qwen3ASRFlashRealtime = Self(modelID: "qwen3-asr-flash-realtime", protocolKind: .qwenRealtime)
    public static let doubaoSeedASRRealtime = Self(modelID: "volc.seedasr.sauc.duration", protocolKind: .doubaoBigModel)
    public static let paraformerRealtimeV2 = Self(modelID: "paraformer-realtime-v2", protocolKind: .qwenRealtime)
    public static let funASRRealtime = Self(modelID: "fun-asr-realtime", protocolKind: .qwenRealtime)
    public static let allCases: [Self] = [.qwen3ASRFlashRealtime, .doubaoSeedASRRealtime, .paraformerRealtimeV2, .funASRRealtime]
    public static let supportedLiveInputCases: [Self] = [.qwen3ASRFlashRealtime, .doubaoSeedASRRealtime]

    public var isValid: Bool { isValidModelCode(rawValue) }
    public var isPreset: Bool { Self.allCases.contains(self) }
    public var supportsLiveInput: Bool {
        isValid && ![Self.paraformerRealtimeV2.rawValue, Self.funASRRealtime.rawValue].contains(rawValue)
    }
    public var normalized: Self {
        Self(modelID: rawValue.trimmingCharacters(in: .whitespacesAndNewlines), protocolKind: protocolKind)
    }
    public var provider: String { protocolKind == .doubaoBigModel ? "火山引擎豆包语音" : "阿里云百炼" }
    public var defaultBaseURL: String { protocolKind.defaultBaseURL }
    public var displayName: String {
        switch self {
        case .qwen3ASRFlashRealtime: "千问 3 ASR 实时"
        case .doubaoSeedASRRealtime: "豆包流式语音识别模型 2.0 · 小时版"
        case .paraformerRealtimeV2: "Paraformer Realtime v2"
        case .funASRRealtime: "Fun-ASR 实时"
        default: rawValue
        }
    }
    public var selectionLabel: String { isPreset ? "\(displayName)（\(rawValue)）" : rawValue }

    private enum CodingKeys: String, CodingKey { case model, protocolKind = "protocol" }
    public init(from decoder: Decoder) throws {
        if let code = try? decoder.singleValueContainer().decode(String.self) {
            guard let model = Self(rawValue: code) else { throw LocalModelConfigurationError.missingASRProtocol }
            self = model
        } else {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.init(modelID: try container.decode(String.self, forKey: .model),
                      protocolKind: try container.decode(ASRProtocolKind.self, forKey: .protocolKind))
            guard isValid else { throw LocalModelConfigurationError.invalidModelID(.asr) }
        }
    }
    public func encode(to encoder: Encoder) throws {
        if isPreset {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        } else {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(rawValue, forKey: .model)
            try container.encode(protocolKind, forKey: .protocolKind)
        }
    }
}

public enum ASRProtocolKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case qwenRealtime
    case doubaoBigModel
    public var id: String { rawValue }
    public var title: String { self == .qwenRealtime ? "千问实时 · WebSocket" : "豆包实时 · WebSocket" }
    public var defaultBaseURL: String {
        self == .qwenRealtime
            ? "wss://dashscope.aliyuncs.com/api-ws/v1/realtime"
            : "wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async"
    }
}

public struct RewriteModel: RawRepresentable, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    public let rawValue: String
    public var id: String { rawValue }
    public init(modelID: String) { rawValue = modelID }
    public init?(rawValue: String) {
        guard isValidModelCode(rawValue) else { return nil }
        self.rawValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    public static let doubaoSeed20Mini = Self(modelID: "doubao-seed-2-0-mini-260428")
    public static let qwenPlus = Self(modelID: "qwen-plus")
    public static let qwenFlash = Self(modelID: "qwen-flash")
    public static let allCases: [Self] = [.doubaoSeed20Mini, .qwenPlus, .qwenFlash]
    public var isPreset: Bool { Self.allCases.contains(self) }
    public var isValid: Bool { isValidModelCode(rawValue) }
    public var normalized: Self { Self(modelID: rawValue.trimmingCharacters(in: .whitespacesAndNewlines)) }
    public var provider: String {
        switch self {
        case .doubaoSeed20Mini: "火山方舟"
        case .qwenPlus, .qwenFlash: "阿里云百炼"
        default: "OpenAI 兼容服务"
        }
    }
    public var defaultBaseURL: String {
        switch self {
        case .doubaoSeed20Mini: "https://ark.cn-beijing.volces.com/api/v3"
        case .qwenPlus, .qwenFlash: "https://dashscope.aliyuncs.com/compatible-mode/v1"
        default: "https://api.openai.com/v1"
        }
    }
    public var requestProtocol: RewriteRequestProtocol {
        switch normalized {
        case .doubaoSeed20Mini: .doubaoChatCompletions
        case .qwenPlus, .qwenFlash: .qwenChatCompletions
        default: .openAIChatCompletions
        }
    }
    public func requestProtocol(for baseURL: String) -> RewriteRequestProtocol {
        let host = URLComponents(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased()
        guard isPreset, host == URLComponents(string: defaultBaseURL)?.host?.lowercased() else {
            return .openAIChatCompletions
        }
        return requestProtocol
    }
    public var displayName: String {
        switch self {
        case .doubaoSeed20Mini: "豆包 Seed 2.0 Mini"
        case .qwenPlus: "千问 Plus"
        case .qwenFlash: "千问 Flash"
        default: rawValue
        }
    }
    public var selectionLabel: String { isPreset ? "\(displayName)（\(rawValue)）" : rawValue }
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let model = Self(rawValue: try container.decode(String.self)) else {
            throw LocalModelConfigurationError.invalidModelID(.rewrite)
        }
        self = model
    }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public enum RewriteRequestProtocol: Equatable, Sendable {
    case doubaoChatCompletions
    case qwenChatCompletions
    case openAIChatCompletions
}

public struct ModelConfiguration: Equatable, Sendable {
    public var asr: ASRModel
    public var rewrite: RewriteModel
    public init(asr: ASRModel, rewrite: RewriteModel) { self.asr = asr; self.rewrite = rewrite }
    public static let `default` = Self(asr: .qwen3ASRFlashRealtime, rewrite: .doubaoSeed20Mini)
}
