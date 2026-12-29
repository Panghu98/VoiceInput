import AppKit

/// Shared by the configuration export sheet and its isolated pasteboard integration test.
enum ModelConfigurationClipboard {
    @discardableResult
    static func copyJSON(_ json: String, to pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(json, forType: .string)
    }
}
