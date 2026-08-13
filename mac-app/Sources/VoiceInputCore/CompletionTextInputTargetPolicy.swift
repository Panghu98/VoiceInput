public enum CompletionTextInputTargetAvailability: Equatable, Sendable {
    case editable
    case secure
    case unavailable
}

public enum CompletionTextInputTargetDecision: Equatable, Sendable {
    case current
    case captured
    case unavailable
}

public enum CompletionTextInputTargetPolicy {
    public static func decide(
        current: CompletionTextInputTargetAvailability,
        hasCapturedTarget: Bool,
        preferCapturedTarget: Bool = false
    ) -> CompletionTextInputTargetDecision {
        if preferCapturedTarget {
            return hasCapturedTarget ? .captured : .unavailable
        }
        switch current {
        case .editable:
            return .current
        case .secure:
            return .unavailable
        case .unavailable:
            return hasCapturedTarget ? .captured : .unavailable
        }
    }
}
