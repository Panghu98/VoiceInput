import SwiftUI
import VoiceInputCore

struct ContentView: View {
    @EnvironmentObject private var model: ApplicationModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if model.isWelcomePresented {
                onboardingContent
            } else {
                applicationContent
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
        .onAppear { model.refreshSetupPermissions() }
        .sheet(isPresented: $model.isSettingsPresented) {
            SettingsPanelView().environmentObject(model)
        }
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

    private var applicationContent: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 22) {
                Label("声流", systemImage: "waveform")
                    .font(.system(size: 23, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.top, 38)
                VStack(spacing: 4) {
                    ForEach([AppPage.home, .statistics, .dictionary, .history]) { page in
                        Button { model.selectedPage = page } label: {
                            Label(page.title, systemImage: page.systemImage)
                                .font(.system(size: 14, weight: model.selectedPage == page ? .medium : .regular))
                                .foregroundStyle(model.selectedPage == page ? Color.primary : Color.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .frame(height: 42)
                                .background(model.selectedPage == page
                                            ? Color.primary.opacity(0.075) : .clear,
                                            in: RoundedRectangle(cornerRadius: 9))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("navigate-" + page.rawValue)
                        .accessibilityAddTraits(model.selectedPage == page ? .isSelected : [])
                    }
                }
                Spacer()
                Divider()
                HStack(spacing: 8) {
                    Button { model.showOnboardingSettings(model.configurationDestination) } label: {
                        HStack(spacing: 7) {
                            Circle().fill(setupStatusColor).frame(width: 7, height: 7)
                                .accessibilityHidden(true)
                            Text(sidebarStatusTitle).font(AppTypography.secondary).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .help(model.configurationStatusDetail)
                    Spacer()
                    Button { model.showSettings() } label: {
                        Image(systemName: "gearshape").frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("打开设置")
                    .accessibilityIdentifier("open-settings")
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 10)
            .frame(width: 205)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 16))
            .padding(10)
            mainPage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    @ViewBuilder private var mainPage: some View {
        switch model.currentPage {
        case .home: HomeView()
        case .statistics: StatisticsView()
        case .dictionary: DictionaryView()
        case .history: HistoryView()
        default: HomeView()
        }
    }

    @ViewBuilder
    private var onboardingContent: some View {
        if let page = model.onboardingSettingsPage {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    model.returnToWelcome()
                } label: {
                    Label("返回欢迎页", systemImage: "chevron.left")
                }
                .buttonStyle(.plain)
                .font(AppTypography.primary)
                .padding(.horizontal, 28)
                .padding(.top, 20)
                .disabled(model.isInputBusy)
                .accessibilityIdentifier("welcome-back")

                switch page {
                case .system: SettingsView(page: .system)
                case .input: SettingsView(page: .input)
                default: SettingsView(page: .models)
                }
            }
            .background(Color(nsColor: .windowBackgroundColor))
        } else {
            WelcomeView()
        }
    }

    private var setupStatusColor: Color {
        model.configurationIssues.isEmpty ? .green : .red
    }

    private var sidebarStatusTitle: String {
        model.configurationIssues.isEmpty ? "已配置" : "未配置"
    }
}

struct SettingsPanelView: View {
    @EnvironmentObject private var model: ApplicationModel

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 4) {
                ForEach(SettingsPage.allCases) { page in
                    Button { model.showSettings(page) } label: {
                        Label(page.title, systemImage: AppPage(rawValue: page.rawValue)!.systemImage)
                            .font(.system(size: 14))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .frame(height: 42)
                            .foregroundStyle(model.settingsPage == page ? Color.primary : Color.secondary)
                            .background(model.settingsPage == page ? Color.primary.opacity(0.075) : .clear,
                                        in: RoundedRectangle(cornerRadius: 9))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings-" + page.rawValue)
                }
                Spacer()
                HStack(spacing: 7) {
                    Circle().fill(model.configurationIssues.isEmpty ? Color.green : .red)
                        .frame(width: 7, height: 7).accessibilityHidden(true)
                    Text(model.configurationIssues.isEmpty ? "已配置" : "未配置")
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                    Spacer()
                }.padding(14)
            }
            .padding(.horizontal, 12).padding(.top, 36).padding(.bottom, 12)
            .frame(width: 182)
            .background(Color.primary.opacity(0.035))
            SettingsView(page: model.settingsPage, showsStatusFooter: false)
                .id(model.settingsPage)
                .padding(.top, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 920, height: 620)
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(alignment: .topTrailing) {
            Button { model.closeSettings() } label: {
                Image(systemName: "xmark").frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(12)
            .accessibilityLabel("关闭设置")
            .accessibilityIdentifier("close-settings")
        }
        .onExitCommand { model.closeSettings() }
        .accessibilityIdentifier("settings-panel")
    }
}
