import AppKit

@MainActor
enum MainWindowSizeMigration {
    static let completedKey = "mainWindowBalancedSizeApplied"

    /// Apply the new default once, then leave subsequent user resizing alone.
    @discardableResult
    static func applyIfNeeded(
        to window: NSWindow,
        isWelcomePresented: Bool,
        defaults: UserDefaults = .standard
    ) -> Bool {
        guard !isWelcomePresented,
              !defaults.bool(forKey: completedKey),
              !window.styleMask.contains(.fullScreen),
              !window.isMiniaturized else { return false }

        window.setContentSize(NSSize(width: WorkbenchLayout.mainWidth, height: WorkbenchLayout.mainHeight))
        defaults.set(true, forKey: completedKey)
        return true
    }
}
