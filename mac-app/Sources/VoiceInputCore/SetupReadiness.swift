import Foundation

public enum SetupStatusTone: Equatable, Sendable {
    case error, warning, normal
}

public enum SetupReadinessStatus: Equatable, Sendable {
    case modelMissing, microphoneMissing, deviceUnavailable, accessibilityMissing, manualPaste, ready

    public var tone: SetupStatusTone {
        switch self {
        case .modelMissing, .microphoneMissing, .deviceUnavailable, .accessibilityMissing: .error
        case .manualPaste: .warning
        case .ready: .normal
        }
    }

    public var title: String {
        switch self {
        case .modelMissing: "模型未配置"
        case .microphoneMissing: "麦克风未授权"
        case .deviceUnavailable: "输入设备不可用"
        case .accessibilityMissing: "自动输入未授权"
        case .manualPaste: "需手动粘贴"
        case .ready: "已配置"
        }
    }
}

/// Readiness uses saved ASR configuration. Rewrite and device readiness do not gate onboarding.
public struct SetupReadiness: Equatable, Sendable {
    public var hasSavedASR: Bool
    public var microphoneAuthorized: Bool
    public var deviceAvailable: Bool
    public var accessibilityAuthorized: Bool
    public var manualPasteSelected: Bool
    public var isCheckingPermissions: Bool
    public var isBusy: Bool

    public init(hasSavedASR: Bool, microphoneAuthorized: Bool, deviceAvailable: Bool,
                accessibilityAuthorized: Bool, manualPasteSelected: Bool,
                isCheckingPermissions: Bool = false, isBusy: Bool = false) {
        self.hasSavedASR = hasSavedASR
        self.microphoneAuthorized = microphoneAuthorized
        self.deviceAvailable = deviceAvailable
        self.accessibilityAuthorized = accessibilityAuthorized
        self.manualPasteSelected = manualPasteSelected
        self.isCheckingPermissions = isCheckingPermissions
        self.isBusy = isBusy
    }

    public var issues: [SetupReadinessStatus] {
        var values: [SetupReadinessStatus] = []
        if !hasSavedASR { values.append(.modelMissing) }
        if !microphoneAuthorized { values.append(.microphoneMissing) }
        if !deviceAvailable { values.append(.deviceUnavailable) }
        if !accessibilityAuthorized && !manualPasteSelected { values.append(.accessibilityMissing) }
        return values
    }

    public var status: SetupReadinessStatus {
        issues.first ?? (accessibilityAuthorized ? .ready : .manualPaste)
    }

    /// The settings indicator requires both models and automatic input, even in manual mode.
    public func configurationIssues(hasCompleteModels: Bool) -> [SetupReadinessStatus] {
        var values: [SetupReadinessStatus] = []
        if !hasSavedASR || !hasCompleteModels { values.append(.modelMissing) }
        if !microphoneAuthorized { values.append(.microphoneMissing) }
        if !deviceAvailable { values.append(.deviceUnavailable) }
        if !accessibilityAuthorized { values.append(.accessibilityMissing) }
        return values
    }

    public var canCompleteAutomatically: Bool {
        hasSavedASR && microphoneAuthorized && accessibilityAuthorized && !isCheckingPermissions && !isBusy
    }

    public var canCompleteManually: Bool {
        hasSavedASR && microphoneAuthorized && !accessibilityAuthorized && !isCheckingPermissions && !isBusy
    }
}

/// A persisted false distinguishes an unfinished first launch from an existing installation.
public struct OnboardingPreferencesStore: @unchecked Sendable {
    public static let completedKey = "onboarding.completed"
    public static let manualPasteKey = "input.manualPasteSelected"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public static func forCurrentProcess(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self {
        guard let index = arguments.firstIndex(of: "--qa-defaults-suite"),
              arguments.indices.contains(index + 1), arguments[index + 1].hasPrefix("VoiceInputQA."),
              let defaults = UserDefaults(suiteName: arguments[index + 1]) else { return Self() }
        return Self(defaults: defaults)
    }

    public func resolveInitialCompletion(hasSavedASR: Bool) -> Bool {
        if defaults.object(forKey: Self.completedKey) != nil {
            return defaults.bool(forKey: Self.completedKey)
        }
        defaults.set(hasSavedASR, forKey: Self.completedKey)
        return hasSavedASR
    }

    public var manualPasteSelected: Bool { defaults.bool(forKey: Self.manualPasteKey) }

    public func resolveManualPaste(accessibilityAuthorized: Bool) -> Bool {
        if accessibilityAuthorized { setManualPaste(false) }
        return manualPasteSelected
    }

    public func complete(manualPaste: Bool) {
        defaults.set(manualPaste, forKey: Self.manualPasteKey)
        defaults.set(true, forKey: Self.completedKey)
    }

    public func setManualPaste(_ selected: Bool) { defaults.set(selected, forKey: Self.manualPasteKey) }
}
