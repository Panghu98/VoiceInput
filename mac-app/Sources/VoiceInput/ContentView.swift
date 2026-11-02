import SwiftUI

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
                    navigationRow(.system)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 225, ideal: 225, max: 280)
            .safeAreaInset(edge: .bottom) {
                if !(model.selectedPage ?? .home).isSettingsPage { setupStatusButton }
            }
        } detail: {
            switch model.selectedPage ?? .home {
            case .home: HomeView()
            case .dictionary: DictionaryView()
            case .history: HistoryView()
            case .models: SettingsView(page: .models)
            case .input: SettingsView(page: .input)
            case .system: SettingsView(page: .system)
            }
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

    private var setupStatusButton: some View {
        Button {
            model.showOnboardingSettings(model.configurationDestination)
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(setupStatusColor)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(sidebarStatusTitle)
                    .font(AppTypography.secondary)
                    .foregroundStyle(setupStatusColor)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isInputBusy)
        .help(model.configurationStatusDetail)
        .accessibilityLabel(sidebarStatusTitle)
        .accessibilityHint(model.configurationStatusDetail)
        .accessibilityIdentifier("sidebar-setup-status")
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private var setupStatusColor: Color {
        model.configurationIssues.isEmpty ? .green : .red
    }

    private var sidebarStatusTitle: String {
        model.configurationIssues.isEmpty ? "已配置" : model.configurationStatusTitle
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
        default: 0
        }
    }
}
