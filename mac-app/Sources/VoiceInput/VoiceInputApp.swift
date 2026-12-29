import AppKit
import Combine
import SwiftUI
import VoiceInputCore

final class VoiceInputAppDelegate: NSObject, NSApplicationDelegate {
    var reopen: (() -> Void)?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        reopen?()
        return true
    }
}

final class VoiceInputAppCoordinator: ObservableObject {
    let model = ApplicationModel()
    private var recorderOverlayController: RecorderOverlayWindowController?
    private var statusController: StatusBarController?
    private var appearanceSubscription: AnyCancellable?
    private var openMainWindow: (() -> Void)?
    weak var mainWindow: NSWindow?

    func applyMainWindowSizeIfNeeded() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.mainWindow else { return }
            MainWindowSizeMigration.applyIfNeeded(to: window, isWelcomePresented: self.model.isWelcomePresented)
        }
    }

    func start(openWindow: @escaping () -> Void) {
        openMainWindow = openWindow
        if appearanceSubscription == nil {
            appearanceSubscription = model.$productPreferences.map(\.appearance).removeDuplicates().sink { appearance in
                switch appearance {
                case .system: NSApp.appearance = nil
                case .light: NSApp.appearance = NSAppearance(named: .aqua)
                case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
                }
            }
        }
        if recorderOverlayController == nil { recorderOverlayController = RecorderOverlayWindowController(model: model) }
        if statusController == nil {
            statusController = StatusBarController(model: model) { [weak self] page in self?.show(page) }
            if ProcessInfo.processInfo.arguments.contains("--show-update-result") {
                model.showSettings(.about)
            } else if ProcessInfo.processInfo.arguments.contains("--update-rolled-back") {
                model.settingsPage = .about
                model.isSettingsPresented = true
                Task { @MainActor [model] in model.updates.showRollback() }
            }
        }
        recorderOverlayController?.synchronize(with: model.recorderState)
    }

    func show(_ page: AppPage = .home) {
        if page == .home { model.showHome() } else { model.selectedPage = page }
        openMainWindow?()
        if let mainWindow {
            if mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
            mainWindow.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func showSettings(_ page: SettingsPage? = nil) {
        model.showSettings(page)
        openMainWindow?()
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main
struct VoiceInputApp: App {
    @NSApplicationDelegateAdaptor(VoiceInputAppDelegate.self) private var delegate
    @StateObject private var coordinator = VoiceInputAppCoordinator()

    var body: some Scene {
        Window("声流", id: "main") {
            MainApplicationView(coordinator: coordinator, delegate: delegate)
        }
        .defaultSize(width: WorkbenchLayout.mainWidth, height: WorkbenchLayout.mainHeight)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands { VoiceInputCommands(coordinator: coordinator) }
    }
}

private struct MainApplicationView: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var coordinator: VoiceInputAppCoordinator
    let delegate: VoiceInputAppDelegate

    var body: some View {
        ContentView().environmentObject(coordinator.model)
            .background(MainWindowReader { window in
                coordinator.mainWindow = window
                window.identifier = NSUserInterfaceItemIdentifier("VoiceInput.main")
                window.tabbingMode = .disallowed
                coordinator.applyMainWindowSizeIfNeeded()
            })
            .onReceive(coordinator.model.$hasCompletedOnboarding.removeDuplicates()) { hasCompletedOnboarding in
                if hasCompletedOnboarding { coordinator.applyMainWindowSizeIfNeeded() }
            }
            .onAppear {
                coordinator.start { openWindow(id: "main") }
                delegate.reopen = { coordinator.show(.home) }
                coordinator.model.refreshSystemStates()
            }
    }
}

private struct MainWindowReader: NSViewRepresentable {
    let onResolve: (NSWindow) -> Void
    func makeNSView(context: Context) -> WindowReadingView { WindowReadingView(onResolve: onResolve) }
    func updateNSView(_ view: WindowReadingView, context: Context) { view.onResolve = onResolve }

    final class WindowReadingView: NSView {
        var onResolve: (NSWindow) -> Void
        init(onResolve: @escaping (NSWindow) -> Void) { self.onResolve = onResolve; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onResolve(window) }
        }
    }
}

private struct VoiceInputCommands: Commands {
    @ObservedObject var coordinator: VoiceInputAppCoordinator

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("关于声流") { coordinator.showSettings(.about) }
            Button("检查更新…") { coordinator.showSettings(.about) }
        }
        CommandGroup(replacing: .appSettings) {
            Button("设置…") { coordinator.showSettings() }.keyboardShortcut(",", modifiers: .command)
            Menu("选择麦克风") { MicrophoneMenuItems(microphone: coordinator.model.microphoneSettings) }
        }
        CommandGroup(replacing: .newItem) {
            Button("打开声流主页") { coordinator.show(.home) }.keyboardShortcut("1", modifiers: .command)
            Button("添加词条…") {
                coordinator.show(.dictionary)
                coordinator.model.isAddingDictionaryWord = true
            }.keyboardShortcut("n", modifiers: .command)
        }
        CommandGroup(after: .sidebar) {
            Divider()
            ForEach([AppPage.home, .statistics, .dictionary, .history]) { page in
                Button(page.title) { coordinator.show(page) }
            }
        }
        CommandGroup(replacing: .help) {
            Link("声流使用说明", destination: URL(string: "https://github.com/Panghu98/VoiceInput#readme")!)
        }
    }
}

private struct MicrophoneMenuItems: View {
    @ObservedObject var microphone: MicrophoneSettingsModel
    var body: some View {
        Picker("输入设备", selection: Binding(
            get: { microphone.selectedUID ?? "" },
            set: { microphone.select($0.isEmpty ? nil : $0) }
        )) {
            Text("跟随系统默认").tag("")
            ForEach(microphone.snapshot.devices) { device in Text(device.name).tag(device.id) }
            if microphone.disconnectedSelection {
                Text((microphone.selectedName ?? "所选麦克风") + "（未连接）")
                    .tag(microphone.selectedUID ?? "").disabled(true)
            }
        }
        .pickerStyle(.inline)
        .disabled(microphone.isRecordingBusy)
        if microphone.snapshot.devices.isEmpty { Text(microphone.currentDeviceDescription) }
    }
}
