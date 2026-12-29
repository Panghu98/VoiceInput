import SwiftUI
import VoiceInputCore

struct ContentView: View {
    @EnvironmentObject private var model: ApplicationModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedSidebarPage: AppPage?
    @State private var showsSidebarFocus = false
    @State private var sidebarFocusMonitor: Any?

    var body: some View {
        Group {
            if model.isWelcomePresented {
                onboardingContent
            } else {
                applicationContent
            }
        }
        .font(AppTypography.primary)
        .frame(minWidth: model.isWelcomePresented ? 980 : WorkbenchLayout.mainWidth,
               minHeight: model.isWelcomePresented ? 700 : WorkbenchLayout.mainHeight)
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
            VStack(alignment: .leading, spacing: 16) {
                Label("声流", systemImage: "waveform")
                    .font(.system(size: 18, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.top, 25)
                VStack(spacing: 4) {
                    ForEach([AppPage.home, .statistics, .dictionary, .history]) { page in
                        Button { model.selectedPage = page } label: {
                            Label(page.title, systemImage: page.systemImage)
                                .font(.system(size: 13, weight: model.selectedPage == page ? .medium : .regular))
                                .foregroundStyle(Color.primary.opacity(model.selectedPage == page ? 1 : 0.82))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(model.selectedPage == page
                                            ? Color.primary.opacity(0.075) : .clear,
                                            in: RoundedRectangle(cornerRadius: 9))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focused($focusedSidebarPage, equals: page)
                        .accessibilityIdentifier("navigate-" + page.rawValue)
                        .accessibilityAddTraits(model.selectedPage == page ? .isSelected : [])
                    }
                }
                // macOS can focus the first button automatically. Only show the ring for keyboard navigation.
                .focusEffectDisabled(!showsSidebarFocus)
                .onAppear {
                    guard sidebarFocusMonitor == nil else { return }
                    sidebarFocusMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
                        guard event.window?.identifier?.rawValue == "VoiceInput.main" else { return event }
                        if event.type == .leftMouseDown {
                            showsSidebarFocus = false
                            if focusedSidebarPage != nil { focusedSidebarPage = nil }
                        } else if event.keyCode == 48 { // Tab or Shift-Tab
                            showsSidebarFocus = true
                        }
                        return event
                    }
                }
                .onDisappear {
                    if let sidebarFocusMonitor { NSEvent.removeMonitor(sidebarFocusMonitor) }
                    sidebarFocusMonitor = nil
                    showsSidebarFocus = false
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
            .padding(.horizontal, 8)
            .frame(width: WorkbenchLayout.sidebarWidth - 12)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
            .padding(6)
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
                            .font(AppTypography.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .frame(height: 34)
                            .foregroundStyle(Color.primary.opacity(model.settingsPage == page ? 1 : 0.82))
                            .background(model.settingsPage == page ? Color.primary.opacity(0.075) : .clear,
                                        in: RoundedRectangle(cornerRadius: 9))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings-" + page.rawValue)
                    .accessibilityAddTraits(model.settingsPage == page ? .isSelected : [])
                }
                Spacer()
            }
            .padding(.horizontal, 8).padding(.top, 44).padding(.bottom, 12)
            .frame(width: WorkbenchLayout.settingsSidebarWidth)
            .background(Color.primary.opacity(0.035))
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Spacer()
                    Button { model.showOnboardingSettings(model.configurationDestination) } label: {
                        HStack(spacing: 5) {
                            Circle().fill(model.configurationIssues.isEmpty ? Color.green : .red)
                                .frame(width: 6, height: 6).accessibilityHidden(true)
                            Text(model.configurationIssues.isEmpty ? "已配置" : "未配置")
                        }
                        .font(AppTypography.secondary)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.primary.opacity(0.035), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(model.configurationStatusDetail)
                    .accessibilityLabel(model.configurationStatusTitle + "，" + model.configurationStatusDetail)
                    Button { model.closeSettings() } label: {
                        Image(systemName: "xmark").frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭设置")
                    .accessibilityIdentifier("close-settings")
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14).padding(.top, 6)
                SettingsView(page: model.settingsPage, showsStatusFooter: false)
                    .id(model.settingsPage)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: WorkbenchLayout.settingsWidth, height: WorkbenchLayout.settingsHeight)
        .background(Color(nsColor: .textBackgroundColor))
        .onExitCommand { model.closeSettings() }
        .accessibilityIdentifier("settings-panel")
    }
}
