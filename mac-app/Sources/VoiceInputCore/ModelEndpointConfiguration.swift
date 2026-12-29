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
        rewriteBaseURL: RewriteModel.doubaoSeed20Mini.defaultBaseURL
    )

    public func baseURL(for stage: ModelStage) -> String {
        stage == .asr ? asrBaseURL : rewriteBaseURL
    }

    public static func isValidBaseURL(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            let components = URLComponents(string: trimmed),
            let scheme = components.scheme?.lowercased(),
            let host = components.host,
            !host.isEmpty
        else { return false }
        let loopback = ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host.lowercased())
        let validScheme = ["https", "wss"].contains(scheme) || (loopback && ["http", "ws"].contains(scheme))
        return validScheme && components.user == nil && components.password == nil && components.fragment == nil
    }

    public static func isValidBaseURL(_ value: String, for stage: ModelStage) -> Bool {
        guard isValidBaseURL(value) else { return false }
        let scheme = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines))?.scheme?.lowercased()
        return stage == .asr ? ["ws", "wss"].contains(scheme ?? "") : ["http", "https"].contains(scheme ?? "")
    }

    public static func chatCompletionsURL(_ value: String) -> URL? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidBaseURL(value, for: .rewrite), var components = URLComponents(string: value) else { return nil }
        while components.path.hasSuffix("/") { components.path.removeLast() }
        if !components.path.hasSuffix("/chat/completions") { components.path += "/chat/completions" }
        return components.url
    }
}
