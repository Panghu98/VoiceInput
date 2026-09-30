import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: ApplicationModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selectedPage) {
                Section("输入") {
                    navigationRow(.home)
                    navigationRow(.dictionary)
                    navigationRow(.history)
                }
                Section("设置") {
                    navigationRow(.models)
                    navigationRow(.input)
                    navigationRow(.privacy)
                    navigationRow(.system)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 9) {
                    Circle()
                        .fill(model.microphoneState == .authorized ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("云端模型").font(AppTypography.primary)
                        Text(model.isModelConfigurationComplete ? "配置完整" : "待配置")
                            .font(AppTypography.primary).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(12)
            }
        } detail: {
            switch model.selectedPage ?? .home {
            case .home: HomeView()
            case .dictionary: DictionaryView()
            case .history: HistoryView()
            case .models: SettingsView(page: .models)
            case .input: SettingsView(page: .input)
            case .privacy: SettingsView(page: .privacy)
            case .system: SettingsView(page: .system)
            }
        }
        .font(AppTypography.primary)
        .frame(minWidth: 980, minHeight: 700)
        .overlay(alignment: .top) {
            if !model.feedbackMessage.isEmpty {
                Label(model.feedbackMessage, systemImage: "checkmark.circle.fill")
                    .font(AppTypography.primary)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.black, in: Capsule())
                    .padding(.top, 14)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .accessibilityLabel(model.feedbackMessage)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: model.feedbackMessage)
        .onExitCommand {
            if model.accessibilityRestartAlert != nil {
                model.deferAccessibilityRestart()
            } else {
                model.handleEscape()
            }
        }
        .alert(item: $model.accessibilityRestartAlert) { alert in
            switch alert {
            case .restartRequired:
                Alert(
                    title: Text("重启以启用 Fn"),
                    message: Text("请先保存设置。"),
                    primaryButton: .default(Text("立即重启")) {
                        model.restartApplication()
                    },
                    secondaryButton: .cancel(Text("稍后")) {
                        model.deferAccessibilityRestart()
                    }
                )
            case .restartFailed:
                Alert(
                    title: Text("重启失败"),
                    message: Text("声流仍在运行，可重试或稍后处理。"),
                    primaryButton: .default(Text("重试重启")) {
                        model.restartApplication()
                    },
                    secondaryButton: .cancel(Text("稍后"))
                )
            }
        }
    }

    private func navigationRow(_ page: AppPage) -> some View {
        Label(page.title, systemImage: page.systemImage)
            .font(AppTypography.primary)
            .tag(page)
    }
}
