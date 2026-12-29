import Foundation

public enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
}

public enum WritingMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case rewrite
    case verbatim

    public var id: String { rawValue }
    public var displayName: String { self == .rewrite ? "轻量改写" : "原声转写" }
    public var detail: String {
        self == .rewrite
            ? "清理无语义口头词、重复和自我修正，保留数字、否定和语气。"
            : "只处理标点和连续重复，尽量保留说话时的词序与用词。"
    }
}

public enum WaveformSensitivity: String, CaseIterable, Codable, Identifiable, Sendable {
    case low
    case standard
    case high

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .low: "低"
        case .standard: "标准"
        case .high: "高"
        }
    }
}

public enum DictionaryWordError: LocalizedError, Equatable {
    case empty
    case duplicate

    public var errorDescription: String? {
        switch self {
        case .empty: "请输入词条"
        case .duplicate: "词条已存在"
        }
    }
}

public struct ProductPreferences: Equatable, Sendable {
    public var writingMode: WritingMode
    public var dictionaryWords: [String]
    public var historyEnabled: Bool
    public var historyRetention: HistoryRetention
    public var grammarValidationEnabled: Bool
    public var waveformSensitivity: WaveformSensitivity
    public var completionSoundEnabled: Bool
    public var rewriteSystemPrompt: String?
    public var appearance: AppAppearance
    public var microphoneDeviceUID: String?
    public var microphoneDeviceName: String?

    public init(
        writingMode: WritingMode,
        dictionaryWords: [String],
        historyEnabled: Bool,
        grammarValidationEnabled: Bool = true,
        waveformSensitivity: WaveformSensitivity = .low,
        completionSoundEnabled: Bool = true,
        rewriteSystemPrompt: String? = nil,
        appearance: AppAppearance = .system,
        microphoneDeviceUID: String? = nil,
        microphoneDeviceName: String? = nil,
        historyRetention: HistoryRetention = .sevenDays
    ) {
        self.writingMode = writingMode
        self.dictionaryWords = dictionaryWords
        self.historyEnabled = historyEnabled
        self.historyRetention = historyRetention
        self.grammarValidationEnabled = grammarValidationEnabled
        self.waveformSensitivity = waveformSensitivity
        self.completionSoundEnabled = completionSoundEnabled
        self.rewriteSystemPrompt = RewritePromptConfiguration.normalized(rewriteSystemPrompt)
        self.appearance = appearance
        self.microphoneDeviceUID = microphoneDeviceUID
        self.microphoneDeviceName = microphoneDeviceUID == nil ? nil : microphoneDeviceName
    }

    public static let `default` = ProductPreferences(
        writingMode: .rewrite,
        dictionaryWords: ["AutoGLM", "Typeless", "Superwhisper"],
        historyEnabled: true,
        grammarValidationEnabled: true,
        waveformSensitivity: .low
    )

    @discardableResult
    public mutating func addDictionaryWord(_ rawWord: String) throws -> Bool {
        let word = rawWord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { throw DictionaryWordError.empty }
        guard !dictionaryWords.contains(word) else { throw DictionaryWordError.duplicate }
        dictionaryWords.append(word)
        return true
    }

    public mutating func removeDictionaryWord(_ word: String) {
        dictionaryWords.removeAll { $0 == word }
    }
}

public struct ProductPreferencesStore: @unchecked Sendable {
    public static let writingModeKey = "writing.mode"
    public static let dictionaryWordsKey = "dictionary.words"
    public static let historyEnabledKey = "history.enabled"
    public static let historyRetentionKey = "history.retentionDays"
    public static let grammarValidationEnabledKey = "grammar.validation.enabled"
    public static let waveformSensitivityKey = "waveform.sensitivity"
    public static let rewriteSystemPromptKey = "rewrite.systemPrompt"
    public static let completionSoundEnabledKey = "feedback.completionSound.enabled"
    public static let appearanceKey = "appearance.mode"
    public static let microphoneDeviceUIDKey = "microphone.deviceUID"
    public static let microphoneDeviceNameKey = "microphone.deviceName"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public static func forCurrentProcess(arguments: [String] = ProcessInfo.processInfo.arguments) -> ProductPreferencesStore {
        guard
            let index = arguments.firstIndex(of: "--qa-defaults-suite"),
            arguments.indices.contains(index + 1),
            arguments[index + 1].hasPrefix("VoiceInputQA."),
            let defaults = UserDefaults(suiteName: arguments[index + 1])
        else { return ProductPreferencesStore() }
        return ProductPreferencesStore(defaults: defaults)
    }

    public func load() -> ProductPreferences {
        let mode = defaults.string(forKey: Self.writingModeKey).flatMap(WritingMode.init(rawValue:)) ?? .rewrite
        let words = defaults.stringArray(forKey: Self.dictionaryWordsKey) ?? ProductPreferences.default.dictionaryWords
        return ProductPreferences(
            writingMode: mode,
            dictionaryWords: words,
            historyEnabled: defaults.object(forKey: Self.historyEnabledKey) == nil
                ? true : defaults.bool(forKey: Self.historyEnabledKey),
            grammarValidationEnabled: defaults.object(forKey: Self.grammarValidationEnabledKey) == nil
                ? true
                : defaults.bool(forKey: Self.grammarValidationEnabledKey),
            waveformSensitivity: defaults.string(forKey: Self.waveformSensitivityKey)
                .flatMap(WaveformSensitivity.init(rawValue:)) ?? .low,
            completionSoundEnabled: defaults.object(forKey: Self.completionSoundEnabledKey) == nil
                ? true : defaults.bool(forKey: Self.completionSoundEnabledKey),
            rewriteSystemPrompt: defaults.string(forKey: Self.rewriteSystemPromptKey),
            appearance: defaults.string(forKey: Self.appearanceKey)
                .flatMap(AppAppearance.init(rawValue:)) ?? .system,
            microphoneDeviceUID: defaults.string(forKey: Self.microphoneDeviceUIDKey),
            microphoneDeviceName: defaults.string(forKey: Self.microphoneDeviceNameKey),
            historyRetention: HistoryRetention(rawValue: defaults.integer(forKey: Self.historyRetentionKey)) ?? .sevenDays
        )
    }

    public func save(_ preferences: ProductPreferences) {
        defaults.set(preferences.writingMode.rawValue, forKey: Self.writingModeKey)
        defaults.set(preferences.dictionaryWords, forKey: Self.dictionaryWordsKey)
        defaults.set(preferences.historyEnabled, forKey: Self.historyEnabledKey)
        defaults.set(preferences.historyRetention.rawValue, forKey: Self.historyRetentionKey)
        defaults.set(preferences.grammarValidationEnabled, forKey: Self.grammarValidationEnabledKey)
        defaults.set(preferences.waveformSensitivity.rawValue, forKey: Self.waveformSensitivityKey)
        defaults.set(preferences.completionSoundEnabled, forKey: Self.completionSoundEnabledKey)
        defaults.set(RewritePromptConfiguration.normalized(preferences.rewriteSystemPrompt), forKey: Self.rewriteSystemPromptKey)
        defaults.set(preferences.appearance.rawValue, forKey: Self.appearanceKey)
        defaults.set(preferences.microphoneDeviceUID, forKey: Self.microphoneDeviceUIDKey)
        defaults.set(preferences.microphoneDeviceUID == nil ? nil : preferences.microphoneDeviceName,
                     forKey: Self.microphoneDeviceNameKey)
    }
}
