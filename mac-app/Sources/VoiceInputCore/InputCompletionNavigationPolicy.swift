public enum InputCompletionDestination: Equatable, Sendable {
    case currentPage
    case history
}

public enum InputCompletionNavigationPolicy {
    public static let destination: InputCompletionDestination = .currentPage
}
