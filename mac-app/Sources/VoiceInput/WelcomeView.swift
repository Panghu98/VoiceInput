import SwiftUI
import VoiceInputCore

/// First-run preparation is separate from the daily navigation and statistics.
struct WelcomeView: View {
    @EnvironmentObject private var model: ApplicationModel
    @State private var isImportPresented = false
    @FocusState private var importButtonFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                welcomeHeading
                VStack(alignment: .leading, spacing: 12) {
                    Text("允许必要权限").font(AppTypography.sectionTitle)
                    VStack(spacing: 0) {
                        microphonePermission
                        Divider()
                        accessibilityPermission
                    }
                    .welcomeCard()
                }
                modelConfiguration
            }
            .padding(.horizontal, 28)
            .padding(.top, 32)
            .padding(.bottom, 24)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            completionControls
        }
        .font(AppTypography.primary)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $isImportPresented, onDismiss: {
            importButtonFocused = true
        }) {
            ModelConfigurationImportSheet()
                .environmentObject(model)
        }
        .onAppear { model.refreshSetupPermissions() }
    }

    private var welcomeHeading: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "waveform")
                .font(.system(size: 28, weight: .medium))
                .frame(width: 48, height: 48)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            Text("欢迎使用声流").font(AppTypography.pageTitle)
            Text("说话，文字就会输入到你正在使用的 App。\n先完成下面的准备。")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var microphonePermission: some View {
        permissionRow(
            title: "麦克风",
            systemImage: "mic",
            purpose: "用于接收你的声音。",
            detail: model.microphonePermissionDetail,
            authorized: model.microphoneState == .authorized,
            checking: model.microphonePermissionFeedback.isChecking
        ) {
            if model.microphoneState != .authorized {
                Button(model.microphonePermissionActionTitle) {
                    model.performMicrophonePermissionAction()
                }
                .disabled(model.isMicrophonePermissionActionDisabled || model.isInputBusy)
                .accessibilityIdentifier("welcome-request-microphone")
            }
            Button(model.microphonePermissionFeedback.isChecking ? "检查中…" : "重新检查") {
                model.checkMicrophonePermission()
            }
            .disabled(model.isMicrophonePermissionActionDisabled || model.isInputBusy)
            .accessibilityLabel("重新检查麦克风权限")
        }
    }

    private var accessibilityPermission: some View {
        permissionRow(
            title: "辅助功能",
            systemImage: "hand.point.up.left",
            purpose: "用于把文字输入到其他 App。",
            detail: model.accessibilityPermissionDetail,
            authorized: model.isAccessibilityAuthorized,
            checking: model.accessibilityPermissionFeedback.isChecking
        ) {
            if !model.isAccessibilityAuthorized || model.accessibilityRestartState.requiresRestart {
                Button(model.accessibilityPermissionActionTitle) {
                    model.performAccessibilityPermissionAction()
                }
                .disabled(model.isAccessibilityPermissionActionDisabled || model.isInputBusy)
                .accessibilityIdentifier("welcome-request-accessibility")
            }
            Button(model.accessibilityPermissionFeedback.isChecking ? "检查中…" : "重新检查") {
                model.checkAccessibilityPermission()
            }
            .disabled(model.isAccessibilityPermissionActionDisabled || model.isInputBusy)
            .accessibilityLabel("重新检查辅助功能权限")
        }
    }

    private func permissionRow<Actions: View>(
        title: String,
        systemImage: String,
        purpose: String,
        detail: String,
        authorized: Bool,
        checking: Bool,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(AppTypography.primary.weight(.medium))
                Text(purpose).font(AppTypography.secondary).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Image(systemName: checking ? "clock" : authorized ? "checkmark.circle" : "exclamationmark.circle")
                        .accessibilityHidden(true)
                    Text(detail)
                }
                .font(AppTypography.secondary)
                .foregroundStyle(checking || authorized ? Color.secondary : Color.orange)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 8) {
                actions()
            }
            .buttonStyle(SettingsActionButtonStyle())
        }
        .padding(16)
    }

    private var modelConfiguration: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("语音识别").font(AppTypography.sectionTitle)
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "cpu")
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 22)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(model.isASRConfigurationReady ? "识别配置已保存" : "配置识别模型")
                            .font(AppTypography.primary.weight(.medium))
                        Text(model.isASRConfigurationReady
                             ? model.savedConfiguration.asr.displayName
                             : "连接识别服务，将声音转换为文字。")
                            .font(AppTypography.secondary)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if model.isASRConfigurationReady {
                            Text("保存配置不代表连接已验证。")
                                .font(AppTypography.secondary)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 12)
                    Text(model.isASRConfigurationReady ? "已保存" : "未配置")
                        .font(AppTypography.secondary)
                        .foregroundStyle(model.isASRConfigurationReady ? Color.secondary : Color.orange)
                }
                HStack(spacing: 12) {
                    Button("导入已有配置…") { isImportPresented = true }
                        .focused($importButtonFocused)
                        .disabled(!model.canImportModelConfiguration)
                        .accessibilityIdentifier("welcome-import-configuration")
                    Button(model.isASRConfigurationReady ? "查看模型配置" : "手动配置") {
                        model.showOnboardingSettings(.models)
                    }
                    .disabled(model.isInputBusy)
                }
                .buttonStyle(SettingsActionButtonStyle())
            }
            .padding(16)
            .welcomeCard()
        }
    }

    private var completionControls: some View {
        VStack(alignment: .trailing, spacing: 10) {
            HStack(spacing: 12) {
                Spacer()
                if !model.isAccessibilityAuthorized {
                    Button("先使用手动粘贴") {
                        model.completeOnboarding(manualPaste: true)
                    }
                    .disabled(!model.canCompleteOnboardingManually)
                    .accessibilityIdentifier("welcome-finish-manual")
                }
                Button("开始使用声流") {
                    model.completeOnboarding(manualPaste: false)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canCompleteOnboarding)
                .accessibilityIdentifier("welcome-finish")
            }
            Text(readinessNote)
                .font(AppTypography.secondary)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .top) { Divider() }
    }

    private var readinessNote: String {
        if model.microphonePermissionFeedback.isChecking || model.accessibilityPermissionFeedback.isChecking {
            return "正在检查权限，请稍候。"
        }
        if model.isInputBusy { return "请等待当前输入结束。" }
        var missing: [String] = []
        if model.microphoneState != .authorized { missing.append("允许麦克风") }
        if !model.isASRConfigurationReady { missing.append("保存语音识别配置") }
        if !missing.isEmpty { return "还需" + missing.joined(separator: "、") + "。" }
        if !model.isAccessibilityAuthorized { return "继续授权辅助功能，或先使用手动粘贴。" }
        return "准备已完成，可以进入主页。"
    }
}

private extension View {
    func welcomeCard() -> some View {
        background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
    }
}
