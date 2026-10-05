public enum MicrophoneRecoveryPolicy {
    public static func canRetry(
        isErrorActive: Bool,
        isShortcutPressed: Bool,
        mode: ShortcutMode
    ) -> Bool {
        isErrorActive && (mode != .hold || !isShortcutPressed)
    }
}
