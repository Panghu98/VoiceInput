public enum AccessibilityPermissionRestartState: Equatable, Sendable {
    case notRequired
    case promptRequired
    case pending
    case restarting
    case failed

    public var requiresRestart: Bool {
        self != .notRequired
    }
}

public enum AccessibilityPermissionRestartAction: Equatable, Sendable {
    case none
    case presentAlert
    case launchApplication
    case terminateCurrentApplication
}

public struct AccessibilityPermissionRestartCoordinator: Equatable, Sendable {
    public private(set) var state: AccessibilityPermissionRestartState = .notRequired
    private var wasAuthorized: Bool

    public init(isAuthorized: Bool) {
        wasAuthorized = isAuthorized
    }

    @discardableResult
    public mutating func updateAuthorization(_ isAuthorized: Bool) -> AccessibilityPermissionRestartAction {
        guard isAuthorized else {
            wasAuthorized = false
            state = .notRequired
            return .none
        }

        defer { wasAuthorized = true }
        guard !wasAuthorized else { return .none }
        state = .promptRequired
        return .presentAlert
    }

    public mutating func deferRestart() {
        guard state == .promptRequired else { return }
        state = .pending
    }

    @discardableResult
    public mutating func beginRestart() -> AccessibilityPermissionRestartAction {
        switch state {
        case .promptRequired, .pending, .failed:
            state = .restarting
            return .launchApplication
        case .notRequired, .restarting:
            return .none
        }
    }

    @discardableResult
    public mutating func completeRestart(succeeded: Bool) -> AccessibilityPermissionRestartAction {
        guard state == .restarting else { return .none }
        guard succeeded else {
            state = .failed
            return .none
        }
        return .terminateCurrentApplication
    }

    public func shouldShowShortcutRestartNotice(isStandaloneFunctionKey: Bool) -> Bool {
        state.requiresRestart && isStandaloneFunctionKey
    }
}
