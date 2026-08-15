import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: ApplicationModel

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
            .navigationSplitViewColumnWidth(min: 170, ideal: 210)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 9) {
                    Circle()
                        .fill(model.microphoneState == .authorized ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("云端模型").font(.caption.weight(.semibold))
                        Text(model.isModelConfigurationComplete ? "配置完整" : "待配置")
                            .font(.caption2).foregroundStyle(.secondary)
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
        .frame(minWidth: 980, minHeight: 700)
        .overlay(alignment: .top) {
            if !model.feedbackMessage.isEmpty {
                Label(model.feedbackMessage, systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.black.opacity(0.82), in: Capsule())
                    .padding(.top, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityLabel(model.feedbackMessage)
            }
        }
        .animation(.easeOut(duration: 0.16), value: model.feedbackMessage)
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
                    title: Text("辅助功能权限已开启"),
                    message: Text("需要重启声流，Fn 全局快捷键才能稳定生效。重启前请先保存正在编辑的设置。"),
                    primaryButton: .default(Text("立即重启")) {
                        model.restartApplication()
                    },
                    secondaryButton: .cancel(Text("稍后")) {
                        model.deferAccessibilityRestart()
                    }
                )
            case .restartFailed:
                Alert(
                    title: Text("未能重新打开声流"),
                    message: Text("当前应用仍在运行。你可以重试重启，或稍后从系统页再次操作。"),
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
            .tag(page)
    }
}
