import Foundation
import Darwin

public struct ASRModelConnectionConfiguration: Codable, Equatable, Sendable {
    public var model: ASRModel
    public var baseURL: String
    public var apiKey: String

    public init(model: ASRModel, baseURL: String, apiKey: String) {
        self.model = model
        self.baseURL = baseURL
        self.apiKey = apiKey
    }

    private enum CodingKeys: String, CodingKey { case model, baseURL, apiKey, protocolKind = "protocol" }
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let code = try container.decode(String.self, forKey: .model)
        if let kind = try container.decodeIfPresent(ASRProtocolKind.self, forKey: .protocolKind) {
            model = ASRModel(modelID: code, protocolKind: kind)
        } else if let legacy = ASRModel(rawValue: code) {
            model = legacy
        } else {
            throw LocalModelConfigurationError.missingASRProtocol
        }
        baseURL = try container.decode(String.self, forKey: .baseURL)
        apiKey = try container.decode(String.self, forKey: .apiKey)
    }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(model.rawValue, forKey: .model)
        if !model.isPreset { try container.encode(model.protocolKind, forKey: .protocolKind) }
        try container.encode(baseURL, forKey: .baseURL)
        try container.encode(apiKey, forKey: .apiKey)
    }
}

public struct RewriteModelConnectionConfiguration: Codable, Equatable, Sendable {
    public var model: RewriteModel
    public var baseURL: String
    public var apiKey: String
    // A missing value identifies configurations created before prompt migration.
    public var systemPrompt: String?

    public init(model: RewriteModel, baseURL: String, apiKey: String, systemPrompt: String? = nil) {
        self.model = model
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.systemPrompt = systemPrompt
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
                apiKey: saved.apiKey,
                systemPrompt: saved.systemPrompt
            )
        }
        return RewriteModelConnectionConfiguration(
            model: model,
            baseURL: model.defaultBaseURL,
            apiKey: "",
            systemPrompt: saved.systemPrompt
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
        let normalized = try normalized(configuration)
        let directoryURL = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directoryURL.path)
        try writeConfiguration(normalized, to: fileURL)
    }

    /// Migrates only a missing field. An explicit JSON prompt always takes precedence.
    @discardableResult
    public func migrateLegacySystemPrompt(_ legacyPrompt: String?) throws -> LocalModelConfiguration {
        var configuration = try load()
        guard configuration.rewrite.systemPrompt == nil else { return configuration }
        configuration.rewrite.systemPrompt = RewritePromptConfiguration.normalized(legacyPrompt)
            ?? RewritePromptConfiguration.defaultText
        let normalized = try normalized(configuration)
        try save(normalized)
        return normalized
    }

    /// Parses before the UI asks to replace the current configuration.
    public func decodeImport(data: Data) throws -> LocalModelConfiguration {
        do {
            let configuration = try JSONDecoder().decode(LocalModelConfiguration.self, from: data)
            return try normalized(configuration, strictProtocols: true)
        } catch let error as LocalModelConfigurationError {
            throw error
        } catch {
            throw LocalModelConfigurationError.invalidFile
        }
    }

    @discardableResult
    public func importConfiguration(from url: URL) throws -> LocalModelConfiguration {
        try importConfiguration(decodeImport(data: Data(contentsOf: url)))
    }

    @discardableResult
    public func importConfiguration(_ configuration: LocalModelConfiguration) throws -> LocalModelConfiguration {
        let normalized = try normalized(configuration, strictProtocols: true)
        try save(normalized)
        return normalized
    }

    public func exportConfiguration(to url: URL) throws {
        try exportJSON(savedConfigurationJSON(), to: url)
    }

    public func savedConfigurationJSON() throws -> String {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { throw CocoaError(.fileReadNoSuchFile) }
        let configuration = try normalized(load(), strictProtocols: true)
        return String(decoding: try encoded(configuration), as: UTF8.self)
    }

    /// Writes the displayed snapshot byte for byte, even when the saved configuration changes.
    public func exportJSON(_ json: String, to url: URL) throws {
        let data = Data(json.utf8)
        _ = try decodeImport(data: data)
        // The export directory belongs to the user; never change its permissions.
        try writeData(data, to: url)
    }

    private func normalized(
        _ configuration: LocalModelConfiguration,
        strictProtocols: Bool = false
    ) throws -> LocalModelConfiguration {
        var normalized = configuration
        normalized.asr.model = configuration.asr.model.normalized
        normalized.rewrite.model = configuration.rewrite.model.normalized
        normalized.asr.baseURL = configuration.asr.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.asr.apiKey = configuration.asr.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.rewrite.baseURL = configuration.rewrite.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.rewrite.apiKey = configuration.rewrite.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.rewrite.systemPrompt = configuration.rewrite.systemPrompt?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? RewritePromptConfiguration.defaultText
        try validate(normalized, requiresKeys: false, strictProtocols: strictProtocols)
        return normalized
    }

    private func writeConfiguration(_ configuration: LocalModelConfiguration, to destination: URL) throws {
        try writeData(encoded(configuration), to: destination)
    }

    private func encoded(_ configuration: LocalModelConfiguration) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(configuration)
    }

    private func writeData(_ data: Data, to destination: URL) throws {
        let temporary = destination.deletingLastPathComponent()
            .appendingPathComponent(".voiceinput-config-\(UUID().uuidString).tmp")
        let descriptor = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL, mode_t(0o600))
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: temporary)
        }
        guard fchmod(descriptor, mode_t(0o600)) == 0 else { throw CocoaError(.fileWriteNoPermission) }
        try handle.write(contentsOf: data)
        try handle.close()
        // Rename commits a fully written, private file without a readable intermediate export.
        guard rename(temporary.path, destination.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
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
        var rewrite = configuration
        if rewrite.systemPrompt == nil { rewrite.systemPrompt = persistedConfiguration.rewrite.systemPrompt }
        persistedConfiguration.rewrite = rewrite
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

    private func validate(
        _ configuration: LocalModelConfiguration,
        requiresKeys: Bool,
        strictProtocols: Bool = false
    ) throws {
        guard configuration.version == 1 else { throw LocalModelConfigurationError.unsupportedVersion }
        guard configuration.asr.model.isValid else { throw LocalModelConfigurationError.invalidModelID(.asr) }
        guard configuration.rewrite.model.isValid else { throw LocalModelConfigurationError.invalidModelID(.rewrite) }
        guard ModelEndpointConfiguration.isValidBaseURL(configuration.asr.baseURL) else {
            throw LocalModelConfigurationError.invalidBaseURL(.asr)
        }
        guard ModelEndpointConfiguration.isValidBaseURL(configuration.rewrite.baseURL) else {
            throw LocalModelConfigurationError.invalidBaseURL(.rewrite)
        }
        if strictProtocols {
            guard configuration.asr.model.supportsLiveInput else {
                throw LocalModelConfigurationError.unsupportedASRModel
            }
            guard ModelEndpointConfiguration.isValidBaseURL(configuration.asr.baseURL, for: .asr) else {
                throw LocalModelConfigurationError.invalidBaseURL(.asr)
            }
            guard ModelEndpointConfiguration.isValidBaseURL(configuration.rewrite.baseURL, for: .rewrite) else {
                throw LocalModelConfigurationError.invalidBaseURL(.rewrite)
            }
        }
        if let prompt = configuration.rewrite.systemPrompt,
           prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw LocalModelConfigurationError.emptySystemPrompt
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
    case invalidFile
    case emptySystemPrompt
    case unsupportedASRModel
    case missingASRProtocol
    case invalidModelID(ModelStage)

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion: "模型配置文件版本不受支持"
        case .invalidBaseURL(let stage): "\(stage.title) Base URL 无效"
        case .missingAPIKey(let stage): "\(stage.title) API Key 不能为空"
        case .invalidFile: "模型配置文件格式无效，请检查 JSON 字段和模型名称"
        case .emptySystemPrompt: "系统提示词不能为空"
        case .unsupportedASRModel: "当前语音识别模型不受支持，请选择千问 3 ASR 实时或豆包流式语音识别"
        case .missingASRProtocol: "自定义 ASR 模型需要指定 protocol，请选择对应的实时识别协议"
        case .invalidModelID(let stage): "\(stage.title)模型 code 不能为空或包含空白字符"
        }
    }
}
