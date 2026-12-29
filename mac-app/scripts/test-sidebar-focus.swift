import AppKit
import SwiftUI
import VoiceInputCore

@main
struct SidebarChecks {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let suite = "com.panghu.voiceinput.qa.sidebar.\(UUID())"
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        defaults.set(true, forKey: OnboardingPreferencesStore.completedKey)
        let model = ApplicationModel(
            localModelStore: LocalModelConfigurationStore(fileURL: root.appendingPathComponent("models.json")),
            historyStore: .init(fileURL: root.appendingPathComponent("history.json")),
            statisticsStore: .init(fileURL: root.appendingPathComponent("statistics.json")),
            modelUsageStore: .init(fileURL: root.appendingPathComponent("usage.json")),
            preferenceStore: .init(defaults: defaults), onboardingStore: .init(defaults: defaults),
            shortcutStore: .init(defaults: defaults),
            diagnosticLog: .init(fileURL: root.appendingPathComponent("diagnostics.log")),
            startsSystemMonitoring: false
        )
        model.prepareForTermination()  // Suppress refreshSetupPermissions on appearance.
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: WorkbenchLayout.mainWidth, height: WorkbenchLayout.mainHeight),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.identifier = NSUserInterfaceItemIdentifier("VoiceInput.main")
        let host = NSHostingView(rootView: ContentView().environmentObject(model))
        window.contentView = host
        func render() {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            precondition(!app.isActive && !window.isVisible && !window.isKeyWindow)
        }

        // Inspect only the four navigation rows. The native ring view is an SDK-specific test probe.
        // Calibrate against the positive Tab case so an SDK change cannot silently pass the test.
        func ringCount() -> Int {
            host.subviews.filter {
                String(describing: type(of: $0)) == "_FocusRingView" &&
                $0.frame.maxX < WorkbenchLayout.sidebarWidth && $0.frame.height == 34
            }.count
        }
        func tab(reverse: Bool = false) {
            app.sendEvent(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: reverse ? [.shift] : [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: reverse ? "\u{19}" : "\t", charactersIgnoringModifiers: "\t",
                isARepeat: false, keyCode: 48
            )!)
            render()
        }
        func mouseDown() {
            app.sendEvent(NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            )!)
            render()
        }

        render()
        window.recalculateKeyViewLoop()
        guard let home = host.nextKeyView, let statistics = home.nextKeyView else {
            preconditionFailure("Missing navigation buttons in the key view loop")
        }
        precondition(window.makeFirstResponder(home))
        render()
        precondition(window.firstResponder === home && ringCount() == 0)
        print("PASS initial focus on Home has no ring")

        // A hidden window does not traverse its key loop, so move the responder explicitly.
        tab()
        precondition(ringCount() == 4)
        precondition(window.makeFirstResponder(statistics))
        render()
        precondition(window.firstResponder === statistics && model.currentPage == .home)
        print("PASS Tab enables keyboard focus independently of selection")

        precondition(window.makeFirstResponder(home))
        render()
        mouseDown()
        model.selectedPage = .statistics
        render()
        precondition(model.currentPage == .statistics && ringCount() == 0 && window.firstResponder !== home)
        for page in [AppPage.dictionary, .history, .home] {
            model.selectedPage = page
            render()
            precondition(model.currentPage == page && ringCount() == 0)
        }
        print("PASS pointer clears the old responder and page changes leave no ring")

        tab(reverse: true)
        precondition(ringCount() == 4)
        let controls = sequence(first: home, next: { $0.nextKeyView }).prefix(12)
        guard let gear = controls.first(where: { $0.frame.size == NSSize(width: 28, height: 28) }) else {
            preconditionFailure("Missing settings button in the key view loop")
        }
        precondition(window.makeFirstResponder(gear))
        render()
        mouseDown()
        precondition(ringCount() == 0 && window.firstResponder === gear)
        print("PASS Shift-Tab restores focus effects and non-navigation focus is preserved")
    }
}
