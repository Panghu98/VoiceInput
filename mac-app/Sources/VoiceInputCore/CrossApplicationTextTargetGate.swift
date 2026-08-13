public enum CrossApplicationTextTargetGate {
    public static func canPostGlobalKeyboardEvent(
        expectedPID: Int32,
        frontmostPID: Int32?
    ) -> Bool {
        frontmostPID == expectedPID
    }
}
