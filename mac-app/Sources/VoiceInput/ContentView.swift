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
            .navigationSplitViewColumnWidth(min: 225, ideal: 225, max: 280)
            .safeAreaInset(edge: .bottom) {
                Text(model.isModelConfigurationComplete ? "模型已配置" : "模型待配置")
                    .font(AppTypography.secondary)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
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
                Text(model.feedbackMessage)
                    .font(AppTypography.primary)
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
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
        Label {
            Text(page.title)
                .foregroundStyle(Color(nsColor: .labelColor))
        } icon: {
            Image(systemName: page.systemImage)
                .foregroundStyle(Color(nsColor: model.selectedPage == page ? .labelColor : .secondaryLabelColor))
                .offset(x: iconLeadingAdjustment(for: page))
                .frame(width: 20, alignment: .leading)
        }
            .font(AppTypography.primary)
            .listItemTint(.monochrome)
            .listRowBackground(
                model.selectedPage == page
                    ? RoundedRectangle(cornerRadius: 8)
                        .fill(Color(nsColor: .unemphasizedSelectedContentBackgroundColor))
                        .padding(.horizontal, 10)
                    : nil
            )
            .background {
                SidebarSelectionAppearance()
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .tag(page)
    }

    private func iconLeadingAdjustment(for page: AppPage) -> CGFloat {
        // Align the visible glyphs within the column, accounting for SF Symbols' side bearings.
        switch page {
        case .home: -0.5
        case .history: 1.5
        case .privacy: -2
        default: 0
        }
    }
}
