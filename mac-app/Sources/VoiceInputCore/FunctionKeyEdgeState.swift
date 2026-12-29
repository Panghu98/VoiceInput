/// Converts Fn changes to edges without synthesizing presses during recovery.
public struct FunctionKeyEdgeState: Sendable {
    public private(set) var isPressed = false
    private var waitsForRelease = false

    public init() {}

    public mutating func handle(keyCode: UInt32, functionDown: Bool) -> ShortcutEvent? {
        // Other modifier events can confirm a missed release, but cannot start Fn.
        guard keyCode == ShortcutConfiguration.functionKeyCode else {
            return functionDown ? nil : reconcile(functionDown: false)
        }
        if waitsForRelease {
            if !functionDown { waitsForRelease = false }
            return nil
        }
        guard functionDown != isPressed else { return nil }
        isPressed = functionDown
        return functionDown ? .pressed : .released
    }

    public mutating func reconcile(functionDown: Bool) -> ShortcutEvent? {
        guard !functionDown else { return nil }
        waitsForRelease = false
        guard isPressed else { return nil }
        isPressed = false
        return .released
    }

    public mutating func reset(functionDown: Bool) -> ShortcutEvent? {
        let released: ShortcutEvent? = isPressed ? .released : nil
        isPressed = false
        waitsForRelease = functionDown
        return released
    }
}
