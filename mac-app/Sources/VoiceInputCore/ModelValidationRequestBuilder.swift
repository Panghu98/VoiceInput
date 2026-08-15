import Foundation

public enum ModelValidationRequestBuilder {
    public static func asrRequest(
        baseURL: String,
        modelID: String,
        apiKey: String
    ) throws -> URLRequest {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { throw ModelValidationRequestError.missingAPIKey }
        let normalizedBaseURL = try normalizedASRBaseURL(baseURL: baseURL, modelID: modelID)
        guard var components = URLComponents(string: normalizedBaseURL) else {
            throw ModelValidationRequestError.invalidASRURL
        }
        var queryItems = components.queryItems ?? []
        if let index = queryItems.firstIndex(where: { $0.name == "model" }) {
            queryItems[index] = URLQueryItem(name: "model", value: modelID)
        } else {
            queryItems.append(URLQueryItem(name: "model", value: modelID))
        }
        components.queryItems = queryItems
        guard let url = components.url else { throw ModelValidationRequestError.invalidASRURL }

        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        request.setValue("realtime=v1", forHTTPHeaderField: "OpenAI-Beta")
        request.setValue("VoiceInput/1", forHTTPHeaderField: "User-Agent")
        return request
    }

    public static func normalizedASRBaseURL(baseURL: String, modelID: String) throws -> String {
        guard modelID.hasPrefix("qwen3-asr-flash-realtime") else {
            throw ModelValidationRequestError.unsupportedRealtimeASRModel
        }
        guard var components = URLComponents(string: baseURL), components.scheme?.lowercased() == "wss" else {
            throw ModelValidationRequestError.invalidASRURL
        }
        let normalizedPath = components.path.hasSuffix("/api-ws/v1/inference")
            ? String(components.path.dropLast("/inference".count)) + "/realtime"
            : components.path
        guard normalizedPath.hasSuffix("/api-ws/v1/realtime") else {
            throw ModelValidationRequestError.incompatibleASREndpoint
        }
        components.path = normalizedPath
        let retainedQueryItems = (components.queryItems ?? []).filter { $0.name != "model" }
        components.queryItems = retainedQueryItems.isEmpty ? nil : retainedQueryItems
        guard let value = components.url?.absoluteString else {
            throw ModelValidationRequestError.invalidASRURL
        }
        return value
    }

    public static func rewriteRequest(
        baseURL: String,
        model: RewriteModel,
        apiKey: String
    ) throws -> URLRequest {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { throw ModelValidationRequestError.missingAPIKey }
        guard var components = URLComponents(string: baseURL), components.scheme?.lowercased() == "https" else {
            throw ModelValidationRequestError.invalidRewriteURL
        }
        var path = components.path
        if !path.hasSuffix("/chat/completions") {
            if path.hasSuffix("/") { path.removeLast() }
            path += "/chat/completions"
        }
        components.path = path
        guard let url = components.url else { throw ModelValidationRequestError.invalidRewriteURL }

        var body: [String: Any] = [
            "model": model.rawValue,
            "messages": [["role": "user", "content": "ping"]],
            "max_tokens": 1,
            "temperature": 0,
            "stream": false,
        ]
        switch model.requestProtocol {
        case .doubaoChatCompletions:
            body["thinking"] = ["type": "disabled"]
        case .qwenChatCompletions:
            body["enable_thinking"] = false
        }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("VoiceInput/1", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }

    public static func errorMessage(forHTTPStatus statusCode: Int) -> String {
        switch statusCode {
        case 401, 403: "鉴权失败，请检查 API Key、地域和模型权限"
        case 404: "连接地址或模型不存在"
        case 408: "连接超时，请检查网络后重试"
        case 429: "请求过于频繁，请稍后重新验证"
        case 500...599: "模型服务暂时不可用，请稍后重试"
        default: "连接失败（HTTP \(statusCode)）"
        }
    }

    public static func isValidRewriteResponse(_ data: Data) -> Bool {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let responseType = object["object"] as? String,
            responseType.hasPrefix("chat.completion"),
            object["choices"] is [Any]
        else { return false }
        return true
    }
}

public enum ModelValidationRequestError: LocalizedError, Equatable {
    case missingAPIKey
    case invalidASRURL
    case incompatibleASREndpoint
    case unsupportedRealtimeASRModel
    case invalidRewriteURL

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey: "请先填写并保存 API Key"
        case .invalidASRURL: "ASR 验证需要 wss 地址"
        case .incompatibleASREndpoint: "Qwen3 实时 ASR 地址需要以 /api-ws/v1/realtime 结尾"
        case .unsupportedRealtimeASRModel: "当前实时输入链路仅支持 Qwen3 ASR Realtime"
        case .invalidRewriteURL: "改写验证需要 https 地址"
        }
    }
}
