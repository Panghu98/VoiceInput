import Foundation

public enum ModelValidationRequestBuilder {
    public static func asrRequest(
        baseURL: String,
        modelID: String,
        apiKey: String
    ) throws -> URLRequest {
        guard let model = ASRModel(rawValue: modelID) else {
            throw ModelValidationRequestError.unsupportedRealtimeASRModel
        }
        return try asrRequest(baseURL: baseURL, model: model, apiKey: apiKey)
    }

    public static func asrRequest(
        baseURL: String,
        model: ASRModel,
        apiKey: String
    ) throws -> URLRequest {
        let model = model.normalized
        guard model.isValid else { throw LocalModelConfigurationError.invalidModelID(.asr) }
        guard model.supportsLiveInput else { throw ModelValidationRequestError.unsupportedRealtimeASRModel }
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { throw ModelValidationRequestError.missingAPIKey }
        let normalizedBaseURL = try normalizedASRBaseURL(baseURL: baseURL, model: model)
        guard var components = URLComponents(string: normalizedBaseURL) else {
            throw ModelValidationRequestError.invalidASRURL
        }
        if model.protocolKind == .qwenRealtime {
            var queryItems = components.queryItems ?? []
            if let index = queryItems.firstIndex(where: { $0.name == "model" }) {
                queryItems[index] = URLQueryItem(name: "model", value: model.rawValue)
            } else {
                queryItems.append(URLQueryItem(name: "model", value: model.rawValue))
            }
            components.queryItems = queryItems
        }
        guard let url = components.url else { throw ModelValidationRequestError.invalidASRURL }

        var request = URLRequest(url: url, timeoutInterval: 10)
        switch model.protocolKind {
        case .qwenRealtime:
            request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
            request.setValue("realtime=v1", forHTTPHeaderField: "OpenAI-Beta")
        case .doubaoBigModel:
            request.setValue(trimmedKey, forHTTPHeaderField: "X-Api-Key")
            request.setValue(model.rawValue, forHTTPHeaderField: "X-Api-Resource-Id")
            request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Api-Request-Id")
            request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Api-Connect-Id")
            request.setValue("-1", forHTTPHeaderField: "X-Api-Sequence")
        }
        request.setValue("VoiceInput/1", forHTTPHeaderField: "User-Agent")
        return request
    }

    public static func normalizedASRBaseURL(baseURL: String, modelID: String) throws -> String {
        guard let model = ASRModel(rawValue: modelID) else {
            throw ModelValidationRequestError.unsupportedRealtimeASRModel
        }
        return try normalizedASRBaseURL(baseURL: baseURL, model: model)
    }

    public static func normalizedASRBaseURL(baseURL: String, model: ASRModel) throws -> String {
        let baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ModelEndpointConfiguration.isValidBaseURL(baseURL, for: .asr),
              var components = URLComponents(string: baseURL) else {
            throw ModelValidationRequestError.invalidASRURL
        }
        switch model.protocolKind {
        case .qwenRealtime:
            let normalizedPath = components.path.hasSuffix("/api-ws/v1/inference")
                ? String(components.path.dropLast("/inference".count)) + "/realtime"
                : components.path
            components.path = normalizedPath
            let retainedQueryItems = (components.queryItems ?? []).filter { $0.name != "model" }
            components.queryItems = retainedQueryItems.isEmpty ? nil : retainedQueryItems
        case .doubaoBigModel:
            break
        }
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
        let model = model.normalized
        guard model.isValid else { throw LocalModelConfigurationError.invalidModelID(.rewrite) }
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { throw ModelValidationRequestError.missingAPIKey }
        guard let url = ModelEndpointConfiguration.chatCompletionsURL(baseURL) else {
            throw ModelValidationRequestError.invalidRewriteURL
        }

        var body: [String: Any] = [
            "model": model.rawValue,
            "messages": [["role": "user", "content": "ping"]],
            "stream": false,
        ]
        let requestProtocol = model.requestProtocol(for: baseURL)
        if requestProtocol != .openAIChatCompletions {
            body["max_tokens"] = 1
            body["temperature"] = 0
        }
        switch requestProtocol {
        case .doubaoChatCompletions:
            body["thinking"] = ["type": "disabled"]
        case .qwenChatCompletions:
            body["enable_thinking"] = false
        case .openAIChatCompletions:
            break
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
    case incompatibleDoubaoASREndpoint
    case unsupportedRealtimeASRModel
    case invalidRewriteURL

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey: "请填写 API Key"
        case .invalidASRURL: "ASR 需要有效的 wss 地址，本机回环服务也可使用 ws"
        case .incompatibleASREndpoint: "Qwen3 实时 ASR 地址需要以 /api-ws/v1/realtime 结尾"
        case .incompatibleDoubaoASREndpoint: "豆包实时 ASR 地址需要以 /api/v3/sauc/bigmodel_async 结尾"
        case .unsupportedRealtimeASRModel: "当前实时输入链路不支持所选 ASR 模型"
        case .invalidRewriteURL: "改写需要有效的 https 地址，本机回环服务也可使用 http"
        }
    }
}
