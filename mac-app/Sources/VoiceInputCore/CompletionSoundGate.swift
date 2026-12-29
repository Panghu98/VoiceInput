/// A successful write may announce itself once, when its confirmation is presented.
public struct CompletionSoundGate: Sendable {
    private var pending = false
    public init() {}
    public mutating func prepare(outcome: CrossApplicationTextInsertionOutcome, enabled: Bool) {
        pending = enabled && outcome.didWriteIntoTarget
    }
    public mutating func consume() -> Bool {
        defer { pending = false }
        return pending
    }
    public mutating func cancel() { pending = false }
}
