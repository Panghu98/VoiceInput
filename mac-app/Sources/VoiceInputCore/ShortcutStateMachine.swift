import Foundation

public enum ShortcutMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case hold
    case toggle

    public var id: String { rawValue }
    public var displayName: String { self == .hold ? "按住说话" : "按键切换" }
}

public enum ShortcutEvent: Sendable {
    case pressed
    case released
}

public enum ShortcutAction: Equatable, Sendable {
    case start
    case stop
    case cancel
    case none
}

public enum ShortcutRecorderState: Equatable, Sendable {
    case idle
    case recording
}

public struct ShortcutStateMachine: Sendable {
    public private(set) var state: ShortcutRecorderState = .idle
    private var awaitsHoldPress = false

    public init() {}

    /// Align a mouse-initiated recording with shortcut handling. Hold mode waits
    /// for a new press before accepting a release from that recording.
    @discardableResult
    public mutating func beginRecording() -> Bool {
        guard state == .idle else { return false }
        state = .recording
        awaitsHoldPress = true
        return true
    }

    public mutating func handle(_ event: ShortcutEvent, mode: ShortcutMode) -> ShortcutAction {
        switch (mode, event, state) {
        case (.hold, .pressed, .recording) where awaitsHoldPress:
            awaitsHoldPress = false
            return .none
        case (.hold, .released, .recording) where awaitsHoldPress:
            return .none
        case (.hold, .pressed, .idle):
            state = .recording
            awaitsHoldPress = false
            return .start
        case (.hold, .released, .recording):
            state = .idle
            awaitsHoldPress = false
            return .stop
        case (.toggle, .pressed, .idle):
            state = .recording
            awaitsHoldPress = false
            return .start
        case (.toggle, .pressed, .recording):
            state = .idle
            awaitsHoldPress = false
            return .stop
        default:
            return .none
        }
    }

    public mutating func cancel() -> ShortcutAction {
        guard state == .recording else { return .none }
        state = .idle
        awaitsHoldPress = false
        return .cancel
    }
}

public struct ShortcutModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let control = ShortcutModifiers(rawValue: 1 << 0)
    public static let option = ShortcutModifiers(rawValue: 1 << 1)
    public static let shift = ShortcutModifiers(rawValue: 1 << 2)
    public static let command = ShortcutModifiers(rawValue: 1 << 3)
}

public struct ShortcutConfiguration: Codable, Equatable, Sendable {
    /// macOS reports the standalone Fn/Globe modifier through `flagsChanged`
    /// with virtual key code 63 rather than as a regular key-down hot key.
    public static let functionKeyCode: UInt32 = 63

    public var keyCode: UInt32
    public var modifiers: ShortcutModifiers
    public var displayName: String

    public init(keyCode: UInt32, modifiers: ShortcutModifiers, displayName: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.displayName = displayName
    }

    public static let functionKey = ShortcutConfiguration(
        keyCode: functionKeyCode,
        modifiers: [],
        displayName: "Fn"
    )

    public static let `default` = functionKey

    public var isStandaloneFunctionKey: Bool {
        keyCode == Self.functionKeyCode && modifiers.isEmpty
    }

    public func effectiveMode(configuredMode: ShortcutMode) -> ShortcutMode {
        isStandaloneFunctionKey ? .toggle : configuredMode
    }
}

public struct ShortcutConfigurationStore: @unchecked Sendable {
    public static let configurationKey = "shortcut.configuration"
    public static let modeKey = "shortcut.mode"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public static func forCurrentProcess(arguments: [String] = ProcessInfo.processInfo.arguments) -> ShortcutConfigurationStore {
        guard
            let index = arguments.firstIndex(of: "--qa-defaults-suite"),
            arguments.indices.contains(index + 1),
            arguments[index + 1].hasPrefix("VoiceInputQA."),
            let defaults = UserDefaults(suiteName: arguments[index + 1])
        else { return ShortcutConfigurationStore() }
        return ShortcutConfigurationStore(defaults: defaults)
    }

    public func loadConfiguration() -> ShortcutConfiguration {
        guard
            let data = defaults.data(forKey: Self.configurationKey),
            let value = try? JSONDecoder().decode(ShortcutConfiguration.self, from: data)
        else { return .default }
        return value
    }

    public func save(configuration: ShortcutConfiguration) {
        if let data = try? JSONEncoder().encode(configuration) {
            defaults.set(data, forKey: Self.configurationKey)
        }
    }

    public func loadMode() -> ShortcutMode {
        guard let value = defaults.string(forKey: Self.modeKey), let mode = ShortcutMode(rawValue: value) else {
            return .toggle
        }
        return mode
    }

    public func save(mode: ShortcutMode) {
        defaults.set(mode.rawValue, forKey: Self.modeKey)
    }
}
