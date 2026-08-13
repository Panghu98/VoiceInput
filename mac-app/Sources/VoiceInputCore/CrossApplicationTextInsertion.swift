import Foundation

public enum CrossApplicationTextInsertionOutcome: Equatable, Sendable {
    case inserted
    case pasted
    case typed
    case copiedToClipboard
    case notInserted

    public var didWriteIntoTarget: Bool {
        switch self {
        case .inserted, .pasted, .typed: true
        case .copiedToClipboard, .notInserted: false
        }
    }

    public var requiresManualPaste: Bool {
        self == .copiedToClipboard
    }
}
