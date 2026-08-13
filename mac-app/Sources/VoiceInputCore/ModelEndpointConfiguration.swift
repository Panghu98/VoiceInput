import Foundation

public enum ModelStage: String, CaseIterable, Codable, Identifiable, Sendable {
    case asr
    case rewrite

    public var id: String { rawValue }
    public var title: String { self == .asr ? "ASR" : "改写" }
}

public struct ModelEndpointConfiguration: Equatable, Sendable {
    public var asrBaseURL: String
    public var rewriteBaseURL: String

    public init(asrBaseURL: String, rewriteBaseURL: String) {
        self.asrBaseURL = asrBaseURL
        self.rewriteBaseURL = rewriteBaseURL
    }

    public static let `default` = ModelEndpointConfiguration(
        asrBaseURL: "wss://dashscope.aliyuncs.com/api-ws/v1/realtime",
        rewriteBaseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1"
    )

    public func baseURL(for stage: ModelStage) -> String {
        stage == .asr ? asrBaseURL : rewriteBaseURL
    }

    public static func isValidBaseURL(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            let components = URLComponents(string: trimmed),
            let scheme = components.scheme?.lowercased(),
            ["https", "wss"].contains(scheme),
            let host = components.host,
            !host.isEmpty
        else { return false }
        return components.user == nil && components.password == nil
    }
}
