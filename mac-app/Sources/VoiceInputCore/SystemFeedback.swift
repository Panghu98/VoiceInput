import Foundation

public enum PermissionCheckFeedback: Equatable, Sendable {
    case idle
    case checking(startedAt: Date)
    case succeeded(checkedAt: Date, detail: String)
    case denied(checkedAt: Date, detail: String)
    case failed(checkedAt: Date, detail: String)

    public var isChecking: Bool {
        if case .checking = self { return true }
        return false
    }

    public var isSuccessful: Bool {
        if case .succeeded = self { return true }
        return false
    }

    public var isFailure: Bool {
        switch self {
        case .denied, .failed: true
        case .idle, .checking, .succeeded: false
        }
    }

    public var checkedAt: Date? {
        switch self {
        case .succeeded(let checkedAt, _), .denied(let checkedAt, _), .failed(let checkedAt, _): checkedAt
        case .idle, .checking: nil
        }
    }

    public var detail: String? {
        switch self {
        case .succeeded(_, let detail), .denied(_, let detail), .failed(_, let detail): detail
        case .idle, .checking: nil
        }
    }
}

public enum FunctionKeySelfTestState: Equatable, Sendable {
    case idle
    case waiting(startedAt: Date, deadline: Date)
    case succeeded(detectedAt: Date)
    case timedOut(checkedAt: Date)
}

public enum FunctionKeySelfTestEventResolution: Equatable, Sendable {
    case notConsumed
    case consumed
    case succeeded
}

public struct FunctionKeySelfTestStateMachine: Equatable, Sendable {
    public private(set) var state: FunctionKeySelfTestState = .idle
    private var shouldConsumeNextRelease = false

    public init() {}

    public mutating func start(now: Date, timeout: TimeInterval = 5) {
        let boundedTimeout = max(timeout, 0)
        state = .waiting(startedAt: now, deadline: now.addingTimeInterval(boundedTimeout))
        shouldConsumeNextRelease = false
    }

    public mutating func handle(
        _ event: ShortcutEvent,
        now: Date
    ) -> FunctionKeySelfTestEventResolution {
        switch (state, event) {
        case (.waiting, .pressed):
            state = .succeeded(detectedAt: now)
            shouldConsumeNextRelease = true
            return .succeeded
        case (.succeeded, .released) where shouldConsumeNextRelease:
            shouldConsumeNextRelease = false
            return .consumed
        default:
            return .notConsumed
        }
    }

    @discardableResult
    public mutating func advance(now: Date) -> Bool {
        guard case .waiting(_, let deadline) = state, now >= deadline else { return false }
        state = .timedOut(checkedAt: now)
        shouldConsumeNextRelease = false
        return true
    }

    public mutating func cancel() {
        state = .idle
        shouldConsumeNextRelease = false
    }

    public func remainingSeconds(at now: Date) -> TimeInterval {
        guard case .waiting(_, let deadline) = state else { return 0 }
        return max(deadline.timeIntervalSince(now), 0)
    }
}

public enum FunctionKeyRegistrationTrigger: String, Equatable, Sendable {
    case startup
    case userPermissionCheck = "user_permission_check"
    case appActive = "app_active"
    case shortcutChanged = "shortcut_changed"
    case permissionResponse = "permission_response"
}

public enum FunctionKeyRegistrationAction: Equatable, Sendable {
    case notApplicable
    case permissionRequired
    case deferred
    case register
}

public enum FunctionKeyRegistrationPolicy {
    public static func action(
        isStandaloneFunctionKey: Bool,
        isAccessibilityAuthorized: Bool,
        isBusy: Bool,
        trigger: FunctionKeyRegistrationTrigger
    ) -> FunctionKeyRegistrationAction {
        guard isStandaloneFunctionKey else { return .notApplicable }
        guard isAccessibilityAuthorized else { return .permissionRequired }
        if isBusy, trigger == .appActive { return .deferred }
        return .register
    }
}
