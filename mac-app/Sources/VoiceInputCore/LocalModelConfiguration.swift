import Foundation

public struct ASRModelConnectionConfiguration: Codable, Equatable, Sendable {
    public var model: ASRModel
    public var baseURL: String
    public var apiKey: String

    public init(model: ASRModel, baseURL: String, apiKey: String) {
        self.model = model
        self.baseURL = baseURL
        self.apiKey = apiKey
    }
}

public struct RewriteModelConnectionConfiguration: Codable, Equatable, Sendable {
    public var model: RewriteModel
    public var baseURL: String
    public var apiKey: String

    public init(model: RewriteModel, baseURL: String, apiKey: String) {
        self.model = model
        self.baseURL = baseURL
        self.apiKey = apiKey
    }
}

public struct LocalModelConfiguration: Codable, Equatable, Sendable {
    public var version: Int
    public var asr: ASRModelConnectionConfiguration
    public var rewrite: RewriteModelConnectionConfiguration

    public init(
        version: Int = 1,
        asr: ASRModelConnectionConfiguration,
        rewrite: RewriteModelConnectionConfiguration
    ) {
        self.version = version
        self.asr = asr
        self.rewrite = rewrite
    }

    public static let `default` = LocalModelConfiguration(
        asr: ASRModelConnectionConfiguration(
            model: .qwen3ASRFlashRealtime,
            baseURL: "wss://dashscope.aliyuncs.com/api-ws/v1/realtime",
            apiKey: ""
        ),
        rewrite: RewriteModelConnectionConfiguration(
            model: .doubaoSeed20Mini,
            baseURL: RewriteModel.doubaoSeed20Mini.defaultBaseURL,
            apiKey: ""
        )
    )

    public func modelConfiguration() -> ModelConfiguration {
        ModelConfiguration(asr: asr.model, rewrite: rewrite.model)
    }

    public func endpointConfiguration() -> ModelEndpointConfiguration {
        ModelEndpointConfiguration(asrBaseURL: asr.baseURL, rewriteBaseURL: rewrite.baseURL)
    }

    public func apiKey(for stage: ModelStage) -> String {
        stage == .asr ? asr.apiKey : rewrite.apiKey
    }
}

public enum RewriteModelSwitchPolicy {
    public static func configuration(
        selecting model: RewriteModel,
        saved: RewriteModelConnectionConfiguration
    ) -> RewriteModelConnectionConfiguration {
        if model == saved.model { return saved }
        if model.provider == saved.model.provider {
            return RewriteModelConnectionConfiguration(
                model: model,
                baseURL: saved.baseURL,
                apiKey: saved.apiKey
            )
        }
        return RewriteModelConnectionConfiguration(
            model: model,
            baseURL: model.defaultBaseURL,
            apiKey: ""
        )
    }
}

public final class LocalModelConfigurationStore: @unchecked Sendable {
    public let fileURL: URL

    public init(fileURL: URL = LocalModelConfigurationStore.productionFileURL) {
        self.fileURL = fileURL.standardizedFileURL
    }

    public static var productionFileURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return root
            .appendingPathComponent("VoiceInput", isDirectory: true)
            .appendingPathComponent("model-config.json", isDirectory: false)
    }

    public static func forCurrentProcess(arguments: [String] = ProcessInfo.processInfo.arguments) -> LocalModelConfigurationStore {
        guard
            let flagIndex = arguments.firstIndex(of: "--qa-model-config"),
            arguments.indices.contains(flagIndex + 1)
        else { return LocalModelConfigurationStore() }

        let requestedURL = URL(fileURLWithPath: arguments[flagIndex + 1]).standardizedFileURL
        let temporaryURL = FileManager.default.temporaryDirectory.standardizedFileURL
        guard requestedURL.path.hasPrefix(temporaryURL.path + "/") else {
            return LocalModelConfigurationStore()
        }
        return LocalModelConfigurationStore(fileURL: requestedURL)
    }

    public func load() throws -> LocalModelConfiguration {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return .default }
        let data = try Data(contentsOf: fileURL)
        let configuration = try JSONDecoder().decode(LocalModelConfiguration.self, from: data)
        try validate(configuration, requiresKeys: false)
        return configuration
    }

    public func save(_ configuration: LocalModelConfiguration) throws {
        let normalized = LocalModelConfiguration(
            version: configuration.version,
            asr: ASRModelConnectionConfiguration(
                model: configuration.asr.model,
                baseURL: configuration.asr.baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                apiKey: configuration.asr.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            ),
            rewrite: RewriteModelConnectionConfiguration(
                model: configuration.rewrite.model,
                baseURL: configuration.rewrite.baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                apiKey: configuration.rewrite.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        )
        try validate(normalized, requiresKeys: false)

        let directoryURL = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directoryURL.path)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(normalized)
        try data.write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    @discardableResult
    public func save(asr configuration: ASRModelConnectionConfiguration) throws -> LocalModelConfiguration {
        var persistedConfiguration = try load()
        persistedConfiguration.asr = configuration
        try save(persistedConfiguration)
        return try load()
    }

    @discardableResult
    public func save(rewrite configuration: RewriteModelConnectionConfiguration) throws -> LocalModelConfiguration {
        var persistedConfiguration = try load()
        persistedConfiguration.rewrite = configuration
        try save(persistedConfiguration)
        return try load()
    }

    @discardableResult
    public func removeAPIKey(for stage: ModelStage) throws -> LocalModelConfiguration {
        var configuration = try load()
        if stage == .asr { configuration.asr.apiKey = "" }
        else { configuration.rewrite.apiKey = "" }
        try save(configuration)
        return configuration
    }

    private func validate(_ configuration: LocalModelConfiguration, requiresKeys: Bool) throws {
        guard configuration.version == 1 else { throw LocalModelConfigurationError.unsupportedVersion }
        guard ModelEndpointConfiguration.isValidBaseURL(configuration.asr.baseURL) else {
            throw LocalModelConfigurationError.invalidBaseURL(.asr)
        }
        guard ModelEndpointConfiguration.isValidBaseURL(configuration.rewrite.baseURL) else {
            throw LocalModelConfigurationError.invalidBaseURL(.rewrite)
        }
        if requiresKeys {
            guard !configuration.asr.apiKey.isEmpty else { throw LocalModelConfigurationError.missingAPIKey(.asr) }
            guard !configuration.rewrite.apiKey.isEmpty else { throw LocalModelConfigurationError.missingAPIKey(.rewrite) }
        }
    }
}

public enum LocalModelConfigurationError: LocalizedError, Equatable {
    case unsupportedVersion
    case invalidBaseURL(ModelStage)
    case missingAPIKey(ModelStage)

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion: "模型配置文件版本不受支持"
        case .invalidBaseURL(let stage): "\(stage.title) Base URL 无效"
        case .missingAPIKey(let stage): "\(stage.title) API Key 不能为空"
        }
    }
}
