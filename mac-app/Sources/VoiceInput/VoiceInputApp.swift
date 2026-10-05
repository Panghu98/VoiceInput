import AppKit
import Combine
import SwiftUI

private final class VoiceInputAppCoordinator: ObservableObject {
    let model = ApplicationModel()
    private var recorderOverlayController: RecorderOverlayWindowController?
    private var appearanceSubscription: AnyCancellable?

    func start() {
        if appearanceSubscription == nil {
            appearanceSubscription = model.$productPreferences
                .map(\.appearance)
                .removeDuplicates()
                .sink { appearance in
                    // nil restores live system inheritance for windows, panels and menus.
                    switch appearance {
                    case .system: NSApp.appearance = nil
                    case .light: NSApp.appearance = NSAppearance(named: .aqua)
                    case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
                    }
                }
        }
        if recorderOverlayController == nil {
            recorderOverlayController = RecorderOverlayWindowController(model: model)
        }
        recorderOverlayController?.synchronize(with: model.recorderState)
    }
}

@main
struct VoiceInputApp: App {
    @StateObject private var coordinator = VoiceInputAppCoordinator()

    var body: some Scene {
        Window("声流", id: "main") {
            ContentView()
                .environmentObject(coordinator.model)
                .onAppear {
                    coordinator.start()
                    coordinator.model.refreshSystemStates()
                }
        }
        .defaultSize(width: 1100, height: 760)
        .windowStyle(.hiddenTitleBar)
        .commands {
            VoiceInputSettingsCommands(model: coordinator.model)
        }

        MenuBarExtra("声流", systemImage: "waveform") {
            MenuBarContent().environmentObject(coordinator.model)
        }
    }
}

private struct VoiceInputSettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var model: ApplicationModel

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("设置…") {
                model.showSettings()
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .keyboardShortcut(",", modifiers: .command)
            .disabled(model.isShortcutSheetPresented)
        }
    }
}

private struct MenuBarContent: View {
    @Environment(\.openWindow) private var openWindow
    @EnvironmentObject private var model: ApplicationModel

    var body: some View {
        Button("打开声流") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("设置…") {
            model.showSettings()
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        .disabled(model.isShortcutSheetPresented)
        Divider()
        Text(model.microphoneState.title)
        Text("快捷键：\(model.shortcutConfiguration.displayName)")
        Divider()
        Button("退出声流", role: .destructive) { model.quitApplication() }
    }
}
