import Foundation

public enum CrossApplicationTextInsertionOutcome: Equatable, Sendable {
    case inserted
    case typed
    case notInserted

    public var didWriteIntoTarget: Bool {
        switch self {
        case .inserted, .typed: true
        case .notInserted: false
        }
    }

    public var requiresManualPaste: Bool {
        false
    }
}
