public enum CrossApplicationTextInsertionAttempt: Equatable, Sendable {
    case clipboardPaste
    case unicodeTyping
    case accessibilitySelectedText
}

public struct CrossApplicationTextInsertionPlan: Equatable, Sendable {
    public var attempts: [CrossApplicationTextInsertionAttempt]

    public init(attempts: [CrossApplicationTextInsertionAttempt]) {
        self.attempts = attempts
    }

    public static let `default` = CrossApplicationTextInsertionPlan(attempts: [
        .clipboardPaste,
        .unicodeTyping,
        .accessibilitySelectedText,
    ])
}
