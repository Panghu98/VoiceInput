import AppKit
import SwiftUI

private final class VoiceInputAppCoordinator: ObservableObject {
    let model = ApplicationModel()
    private var recorderOverlayController: RecorderOverlayWindowController?

    func start() {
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

        MenuBarExtra("声流", systemImage: "waveform") {
            MenuBarContent().environmentObject(coordinator.model)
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
        Divider()
        Text(model.microphoneState.title)
        Text("快捷键：\(model.shortcutConfiguration.displayName)")
        Divider()
        Button("退出声流", role: .destructive) { model.quitApplication() }
    }
}
