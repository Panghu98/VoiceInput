import AppKit
import SwiftUI
import VoiceInputCore

struct SettingsView: View {
    @EnvironmentObject private var model: ApplicationModel
    let page: SettingsPage
    var showsStatusFooter = true
    @State private var promptBeforeReset: String?
    @State private var credentialRemovalStage: ModelStage?
    @State private var configurationSheet: ModelConfigurationTransferSheet?
    @State private var lastTransferSheet: ModelConfigurationTransferSheet?
    @FocusState private var transferButtonFocused: ModelConfigurationTransferSheet?
    @FocusState private var promptFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(page.title).font(AppTypography.pageTitle)
                    Spacer()
                    if page == .models { configurationTransferButtons }
                }
                pageContent
            }
            .padding(28)
            .padding(.bottom, 36)
            .frame(maxWidth: 900, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .font(AppTypography.primary)
        .buttonStyle(SettingsActionButtonStyle())
        .background(Color(nsColor: .textBackgroundColor))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsStatusFooter { ConfigurationStatusFooter(
                ready: model.configurationIssues.isEmpty,
                title: model.configurationStatusTitle,
                detail: model.configurationStatusDetail,
                canNavigate: model.configurationDestination.rawValue != page.rawValue,
                isBusy: model.isInputBusy
            ) { model.showOnboardingSettings(model.configurationDestination) } }
        }
        .sheet(isPresented: $model.isShortcutSheetPresented) {
            ShortcutCaptureSheet().environmentObject(model)
        }
        .alert(credentialRemovalStage == .asr ? "移除语音识别的 API Key？" : "移除轻量改写的 API Key？", isPresented: Binding(
            get: { credentialRemovalStage != nil },
            set: { if !$0 { credentialRemovalStage = nil } }
        ), presenting: credentialRemovalStage) { stage in
            Button("取消", role: .cancel) {}
            Button("移除密钥", role: .destructive) {
                model.removeCredential(stage)
            }
        } message: { stage in
            Text("将移除\(stage == .asr ? "语音识别" : "轻量改写")的 API Key。移除后，需要重新填写该阶段的密钥才能继续使用。")
        }
        .sheet(item: $configurationSheet, onDismiss: {
            transferButtonFocused = lastTransferSheet
        }) { sheet in
            switch sheet {
            case .importConfiguration:
                ModelConfigurationImportSheet {
                    promptBeforeReset = nil
                    promptFocused = false
                }
                .environmentObject(model)
            case .exportConfiguration:
                ModelConfigurationExportSheet().environmentObject(model)
            }
        }
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .models:
            modelSettings
        case .input:
            settingsSection(title: "麦克风") {
                MicrophoneSettingsView(microphone: model.microphoneSettings,
                    permission: model.microphoneState,
                    permissionAction: model.performMicrophonePermissionAction)
            }
            shortcutSettings
            inputPreferenceSettings
        case .system:
            appearanceSettings
            systemSettings
            historySettings
            permissionSettings
            aboutApplicationSettings
            diagnosticSettings
        case .about:
            AboutView()
        }
    }

    private var modelSettings: some View {
        VStack(alignment: .leading, spacing: 20) {
            modelStageCard(.asr)
            modelStageCard(.rewrite)
            modelConfigurationTransferControls
        }
    }

    private var configurationTransferButtons: some View {
        HStack(spacing: 8) {
            Button("导入配置…") { presentTransfer(.importConfiguration) }
                .disabled(!model.canImportModelConfiguration)
                .focused($transferButtonFocused, equals: .importConfiguration)
                .help("选择文件或粘贴 JSON 导入模型配置")
            Button("导出配置…") { presentTransfer(.exportConfiguration) }
                .focused($transferButtonFocused, equals: .exportConfiguration)
                .help("复制已保存的 JSON 或导出配置文件")
        }
    }

    private func presentTransfer(_ sheet: ModelConfigurationTransferSheet) {
        lastTransferSheet = sheet
        configurationSheet = sheet
    }

    private var modelConfigurationTransferControls: some View {
        HStack(spacing: 10) {
            Text("两阶段独立保存；验证不自动保存。")
                .foregroundStyle(.secondary)
            Spacer()
            Button("配置文件") { model.openModelConfigurationInFinder() }
                .help(model.modelConfigurationFilePath)
        }
        .font(AppTypography.secondary)
    }

    private func modelStageCard(_ stage: ModelStage) -> some View {
        let isASR = stage == .asr
        let hasKey = isASR ? model.hasASRAPIKey : model.hasRewriteAPIKey
        let validationState = model.validationState(for: stage)
        let isDirty = model.isModelConfigurationDirty(stage)
        let apiKeyHelp = isASR ? model.draftASR.apiKeyHelp : model.draftRewrite.apiKeyHelp
        let usesPresetEndpoint = isASR
            ? model.draftASR.isPreset
                && URLComponents(string: model.draftEndpoints.asrBaseURL)?.host?.lowercased()
                    == URLComponents(string: model.draftASR.defaultBaseURL)?.host?.lowercased()
            : model.draftRewrite.requestProtocol(for: model.draftEndpoints.rewriteBaseURL) != .openAIChatCompletions

        return VStack(alignment: .leading, spacing: 12) {
            Text(isASR ? "语音识别" : "轻量改写")
                .font(AppTypography.sectionTitle).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 14) {
                modelField("模型 code") {
                    TextField(isASR ? "填写模型 code 或资源 ID" : "填写服务提供的模型 code", text: modelCodeBinding(stage))
                        .textFieldStyle(.roundedBorder).font(.system(size: 12, design: .monospaced))
                        .accessibilityLabel(isASR ? "ASR 模型 code 或资源 ID" : "改写模型 code")
                        .accessibilityIdentifier(isASR ? "asr-model-code" : "rewrite-model-code")
                }
                modelField("Base URL") {
                    TextField(isASR ? "wss://服务地址" : "https://服务地址/v1", text: endpointBinding(stage))
                        .textFieldStyle(.roundedBorder).font(.system(size: 12, design: .monospaced))
                        .accessibilityLabel("\(stage.title) Base URL")
                        .accessibilityIdentifier(isASR ? "asr-base-url" : "rewrite-base-url")
                }
                modelField("API Key") {
                    SecureField("输入 API Key", text: apiKeyBinding(stage))
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("\(stage.title) API Key")
                        .accessibilityIdentifier(isASR ? "asr-api-key" : "rewrite-api-key")
                }
                HStack {
                    Spacer()
                    if usesPresetEndpoint {
                        Link("获取 API Key", destination: apiKeyHelp.url)
                            .help(apiKeyHelp.hoverText).accessibilityLabel(apiKeyHelp.accessibilityLabel)
                    } else {
                        Text("API Key 由你的服务商提供。")
                            .font(AppTypography.secondary).foregroundStyle(.secondary)
                    }
                    if hasKey, !isDirty {
                        Button("移除密钥") { credentialRemovalStage = stage }
                            .buttonStyle(SettingsActionButtonStyle(isDestructive: true))
                            .accessibilityLabel("移除\(stage == .asr ? "语音识别" : "轻量改写")密钥")
                    }
                }
                Text(isASR
                     ? "当前协议：\(model.draftASR.protocolKind.title)。可在协议选项中更换。"
                     : "大模型需兼容 OpenAI Chat Completions 协议。")
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if isASR {
                    DisclosureGroup("协议选项") {
                        VStack(alignment: .leading, spacing: 14) {
                            modelField("识别协议") {
                                Picker("ASR 识别协议", selection: asrProtocolBinding) {
                                    ForEach(ASRProtocolKind.allCases) { value in Text(value.title).tag(value) }
                                }.labelsHidden().accessibilityIdentifier("asr-protocol")
                            }
                            Text("服务需兼容所选实时识别协议。")
                                .font(AppTypography.secondary).foregroundStyle(.secondary)
                            if model.draftASR.protocolKind == .doubaoBigModel {
                                Text("豆包的模型 code 填写资源 ID，例如 volc.seedasr.sauc.duration。")
                                    .font(AppTypography.secondary).foregroundStyle(.secondary)
                            }
                        }.padding(.top, 12)
                    }.accessibilityIdentifier("asr-connection-options")
                }
                if !isASR {
                    Divider()
                    settingsRow(title: "语法校验") {
                        Toggle("语法校验", isOn: Binding(
                            get: { model.productPreferences.grammarValidationEnabled },
                            set: { model.setGrammarValidationEnabled($0) }
                        )).labelsHidden().accessibilityLabel("语法校验")
                    }
                    rewritePromptEditor
                }
                if let error = model.modelConfigurationErrors[stage] {
                    Label(error, systemImage: "exclamationmark.circle")
                        .foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
                validationFeedback(validationState)
                Divider()
                HStack(spacing: 10) {
                    Text(configurationStatus(isDirty: isDirty, hasKey: hasKey, validationState: validationState))
                        .foregroundStyle(isDirty ? Color.orange : Color.secondary)
                    Spacer()
                    Button(validationButtonTitle(validationState)) { model.validateConnection(stage) }
                        .disabled(validationState.isValidating)
                        .accessibilityLabel("验证\(stage.title)连接")
                        .help("使用当前填写内容发起最小真实请求，不会自动保存")
                    Button("保存") {
                        model.saveModelConfiguration(stage)
                        if stage == .rewrite {
                            if model.modelConfigurationErrors[stage] != nil { promptFocused = true }
                            else { promptBeforeReset = nil }
                        }
                    }
                    .disabled(!isDirty || validationState.isValidating)
                    .accessibilityLabel(isASR ? "保存 ASR 配置" : "保存改写配置")
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
            .toggleStyle(SettingsSwitchStyle())
            .controlSize(.regular)
        }
    }

    private func modelField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Text(title).frame(width: 96, alignment: .leading)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }.frame(minHeight: 32)
    }

    private var rewritePromptEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            HStack {
                Text("系统提示词")
                Spacer()
                Button {
                    promptBeforeReset = model.draftRewritePrompt
                    model.draftRewritePrompt = RewritePromptConfiguration.defaultText
                    model.modelConfigurationDidChange(.rewrite)
                } label: {
                    Text("重置为默认")
                }
                .disabled(model.draftRewritePrompt == RewritePromptConfiguration.defaultText)
                .accessibilityLabel("重置改写提示词为默认")
            }
            TextEditor(text: Binding(
                get: { model.draftRewritePrompt },
                set: {
                    model.draftRewritePrompt = $0
                    promptBeforeReset = nil
                    model.modelConfigurationDidChange(.rewrite)
                }
            ))
            .font(AppTypography.primary)
            .scrollContentBackground(.hidden)
            .padding(8)
            .frame(height: 156)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor)))
            .focused($promptFocused)
            .accessibilityLabel("改写系统提示词")
            HStack {
                Text("只影响轻量改写，修改后需保存。")
                    .foregroundStyle(.secondary)
                Spacer()
                if let previous = promptBeforeReset {
                    Button("撤销重置") {
                        model.draftRewritePrompt = previous
                        promptBeforeReset = nil
                        model.modelConfigurationDidChange(.rewrite)
                    }
                }
            }
        }
    }

    private func endpointBinding(_ stage: ModelStage) -> Binding<String> {
        Binding(
            get: { stage == .asr ? model.draftEndpoints.asrBaseURL : model.draftEndpoints.rewriteBaseURL },
            set: {
                if stage == .asr { model.draftEndpoints.asrBaseURL = $0 }
                else { model.draftEndpoints.rewriteBaseURL = $0 }
                model.modelConfigurationDidChange(stage)
            }
        )
    }

    private func apiKeyBinding(_ stage: ModelStage) -> Binding<String> {
        Binding(
            get: { stage == .asr ? model.pendingASRAPIKey : model.pendingRewriteAPIKey },
            set: {
                if stage == .asr { model.pendingASRAPIKey = $0 }
                else { model.pendingRewriteAPIKey = $0 }
                model.modelConfigurationDidChange(stage)
            }
        )
    }

    private func modelCodeBinding(_ stage: ModelStage) -> Binding<String> {
        Binding(
            get: { stage == .asr ? model.draftASR.rawValue : model.draftRewrite.rawValue },
            set: {
                if stage == .asr { model.draftASR = ASRModel(modelID: $0, protocolKind: model.draftASR.protocolKind) }
                else { model.draftRewrite = RewriteModel(modelID: $0) }
                model.modelConfigurationDidChange(stage)
            }
        )
    }

    private var asrProtocolBinding: Binding<ASRProtocolKind> {
        Binding(
            get: { model.draftASR.protocolKind },
            set: {
                model.draftASR = ASRModel(modelID: model.draftASR.rawValue, protocolKind: $0)
                model.modelConfigurationDidChange(.asr)
            }
        )
    }

    private func validationButtonTitle(_ state: ModelConnectionValidationState) -> String {
        switch state {
        case .failed: "重新验证"
        case .validating: "正在验证"
        default: "验证连接"
        }
    }

    private func configurationStatus(
        isDirty: Bool,
        hasKey: Bool,
        validationState: ModelConnectionValidationState
    ) -> String {
        let status = isDirty ? "未保存" : hasKey ? "已保存" : "未配置"
        if case .idle = validationState, hasKey || isDirty {
            return "\(status) · 未验证"
        }
        return status
    }

    @ViewBuilder
    private func validationFeedback(_ state: ModelConnectionValidationState) -> some View {
        switch state {
        case .idle:
            EmptyView()
        case .validating:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在连接模型服务")
                    .font(AppTypography.primary).foregroundStyle(.secondary)
            }
        case .succeeded:
            Label("连接可用", systemImage: "checkmark.circle.fill")
                .font(AppTypography.primary).foregroundStyle(.green)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(AppTypography.primary).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var inputPreferenceSettings: some View {
        settingsSection(title: "输入反馈") {
            settingsRow(title: "输入完成提示音") {
                HStack(spacing: 12) {
                    Button("试听") { model.previewCompletionSound() }
                        .accessibilityLabel("试听输入完成提示音")
                    Toggle("输入完成提示音", isOn: Binding(
                        get: { model.productPreferences.completionSoundEnabled },
                        set: { model.setCompletionSoundEnabled($0) }
                    ))
                    .labelsHidden().accessibilityLabel("输入完成提示音")
                }
            }
            .help("成功写入后播放轻快双音")
            Divider()
            settingsRow(title: "波形灵敏度") {
                Picker("波形灵敏度", selection: Binding(
                    get: { model.productPreferences.waveformSensitivity },
                    set: { model.setWaveformSensitivity($0) }
                )) {
                    ForEach(WaveformSensitivity.allCases) { sensitivity in
                        Text(sensitivity.displayName).tag(sensitivity)
                    }
                }
                .labelsHidden()
                .frame(width: 150)
                .accessibilityLabel("波形灵敏度")
            }
            .help("仅影响波形，不改变录音音量")

        }
    }

    private var shortcutSettings: some View {
        settingsSection(title: "快捷键") {
            settingsRow(title: "录音快捷键") {
                HStack(spacing: 10) {
                    Text(model.shortcutConfiguration.displayName)
                        .font(AppTypography.primary.monospaced())
                        .foregroundStyle(.secondary)
                    Button("更改") { model.beginShortcutCapture() }
                        .accessibilityLabel("更改录音快捷键")
                }
            }
            Divider()
            settingsRow(title: "触发方式") {
                Picker("触发方式", selection: Binding(
                    get: { model.effectiveShortcutMode },
                    set: { model.saveShortcutMode($0) }
                )) {
                    ForEach(ShortcutMode.allCases) { mode in Text(mode.displayName).tag(mode) }
                }
                .labelsHidden()
                .frame(width: 130)
                .disabled(model.shortcutConfiguration.isStandaloneFunctionKey)
                .accessibilityHint(
                    model.shortcutConfiguration.isStandaloneFunctionKey
                        ? "Fn 固定为按一次开始、再按一次结束"
                        : "选择按住说话或按键切换"
                )
            }
            if model.shortcutConfiguration.isStandaloneFunctionKey {
                Divider()
                settingsRow(title: "Fn 监听", detail: model.functionKeyListenerDetail) {
                    Button(model.isFunctionKeySelfTestRunning ? "取消" : "测试") {
                        if model.isFunctionKeySelfTestRunning {
                            model.cancelFunctionKeySelfTest()
                        } else {
                            model.startFunctionKeySelfTest()
                        }
                    }
                    .disabled(model.isFunctionKeySelfTestActionDisabled)
                    .accessibilityLabel(model.functionKeySelfTestButtonTitle)
                }
                if let detail = model.functionKeySelfTestDetail {
                    functionKeySelfTestFeedback(detail)
                }
            }
            if model.shouldShowShortcutRestartNotice, model.accessibilityRestartAlert == nil {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Label(model.shortcutRestartNoticeMessage, systemImage: "exclamationmark.circle")
                        .font(AppTypography.primary)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Button(model.shortcutRestartActionTitle) {
                        model.restartApplication()
                    }
                    .font(AppTypography.primary)
                    .disabled(model.isAccessibilityPermissionActionDisabled)
                    .accessibilityLabel(model.shortcutRestartActionTitle)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(
                    "\(model.shortcutRestartNoticeMessage)，\(model.shortcutRestartActionTitle)"
                )
            }
            if !model.shortcutError.isEmpty {
                HStack {
                    Label(model.shortcutError, systemImage: "exclamationmark.triangle")
                        .font(AppTypography.primary).foregroundStyle(.orange)
                    Spacer()
                    if model.isShortcutAccessibilityPermissionRequired {
                        Button("授权辅助功能") {
                            model.requestShortcutAccessibilityPermission()
                        }
                        .font(AppTypography.primary)
                    }
                }
            }
        }
    }

    private var historySettings: some View {
        settingsSection(title: "历史记录") {
            settingsRow(title: "保存到本机", detail: "关闭后仅保留本次会话最近结果，5 分钟后移除。") {
                Toggle("保存历史到本机", isOn: Binding(
                    get: { model.productPreferences.historyEnabled },
                    set: { model.setHistoryEnabled($0) }
                )).labelsHidden()
            }
            Divider()
            settingsRow(title: "保留时间", detail: "过期文字自动清理，已清理记录不会恢复。") {
                Picker("历史保留时间", selection: Binding(
                    get: { model.productPreferences.historyRetention },
                    set: { model.setHistoryRetention($0) }
                )) {
                    ForEach(HistoryRetention.allCases) { retention in
                        Text(retention.title + (retention == .sevenDays ? "（默认）" : "")).tag(retention)
                    }
                }
                .labelsHidden().frame(width: 150)
                .accessibilityIdentifier("history-retention")
            }
            Text("用量统计独立保留最近 3 个月。")
                .font(AppTypography.secondary).foregroundStyle(.secondary)
            if let notice = model.historyNotice {
                Text(notice).font(AppTypography.secondary).foregroundStyle(.red)
            }
        }
    }

    private var appearanceSettings: some View {
        settingsSection(title: "外观") {
            settingsRow(title: "主题") {
                Picker("主题", selection: Binding(
                    get: { model.productPreferences.appearance },
                    set: { model.setAppearance($0) }
                )) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Text(appearance.displayName).tag(appearance)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 132)
                .accessibilityLabel("主题")
                .accessibilityIdentifier("appearance-mode")
            }
        }
    }

    private var systemSettings: some View {
        settingsSection(title: "登录项") {
            settingsRow(title: "登录时启动", detail: launchAtLoginDetail) {
                Toggle("登录时启动", isOn: Binding(
                    get: { model.launchAtLoginState.isEnabled },
                    set: { model.setLaunchAtLogin($0) }
                ))
                .labelsHidden().accessibilityLabel("登录时启动")
            }
            if model.launchAtLoginState == .requiresApproval {
                HStack {
                    Label("macOS 要求你在登录项中确认声流。", systemImage: "exclamationmark.circle")
                        .font(AppTypography.primary).foregroundStyle(.orange)
                    Spacer()
                    Button("打开登录项设置") { model.openLoginItemSettings() }
                }
            }
        }
    }

    private var launchAtLoginDetail: String? {
        switch model.launchAtLoginState {
        case .enabled, .disabled: nil
        case .requiresApproval, .unavailable, .failed: model.launchAtLoginState.message
        }
    }

    private var applicationVersion: ApplicationVersion {
        ApplicationVersion(infoDictionary: Bundle.main.infoDictionary)
    }

    private var aboutApplicationSettings: some View {
        settingsSection(title: "关于声流") {
            settingsRow(title: "版本") {
                Text(applicationVersion.displayName)
                    .font(AppTypography.primary.monospaced())
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(applicationVersion.accessibilityDescription)
        }
    }

    private var diagnosticSettings: some View {
        settingsSection(title: "诊断", subtitle: "仅记录阶段、耗时和脱敏错误。") {
            settingsRow(title: "诊断日志") {
                Button("在 Finder 中显示") { model.openDiagnosticLogInFinder() }
            }
            .help("当前日志 + 4 份轮转（约 5 MB） · \(model.diagnosticLogFilePath)")
            .accessibilityElement(children: .combine)
            .accessibilityLabel("诊断日志，当前日志加四份轮转，约五 MB，\(model.diagnosticLogFilePath)")
        }
    }

    private var permissionSettings: some View {
        settingsSection(title: "权限", subtitle: "打开系统设置后，返回这里重新检查。") {
            settingsRow(title: "麦克风", detail: "用于录制语音。\(model.microphonePermissionDetail)") {
                HStack(spacing: 10) {
                    permissionFeedbackIcon(model.microphonePermissionFeedback)
                    if model.microphoneState != .authorized {
                        Button(model.microphonePermissionActionTitle) {
                            model.performMicrophonePermissionAction()
                        }
                        .disabled(model.isMicrophonePermissionActionDisabled || model.isInputBusy)
                    }
                    Button(model.microphonePermissionFeedback.isChecking ? "检查中…" : "重新检查") {
                        model.checkMicrophonePermission()
                    }
                    .disabled(model.isMicrophonePermissionActionDisabled || model.isInputBusy)
                    .accessibilityLabel("重新检查麦克风权限")
                }
            }
            Divider()
            settingsRow(title: "辅助功能", detail: "用于快捷键与自动输入文字。\(model.accessibilityPermissionDetail)") {
                HStack(spacing: 10) {
                    permissionFeedbackIcon(model.accessibilityPermissionFeedback)
                    if !model.isAccessibilityAuthorized || model.accessibilityRestartState.requiresRestart {
                        Button(model.accessibilityPermissionActionTitle) {
                            model.performAccessibilityPermissionAction()
                        }
                        .disabled(model.isAccessibilityPermissionActionDisabled || model.isInputBusy)
                    }
                    Button(model.accessibilityPermissionFeedback.isChecking ? "检查中…" : "重新检查") {
                        model.checkAccessibilityPermission()
                    }
                    .disabled(model.isAccessibilityPermissionActionDisabled || model.isInputBusy)
                    .accessibilityLabel("重新检查辅助功能权限")
                }
            }
            Divider()
            settingsRow(title: "手动粘贴", detail: model.isAccessibilityAuthorized
                        ? "辅助功能已授权，可以自动输入文字。"
                        : "生成的文字复制到剪贴板，由你粘贴到目标位置。") {
                Toggle("手动粘贴", isOn: Binding(
                    get: { model.usesManualPaste },
                    set: { model.setManualPasteEnabled($0) }
                ))
                .labelsHidden()
                .disabled(model.isAccessibilityAuthorized || model.isInputBusy)
                .accessibilityLabel("手动粘贴")
            }
        }
    }

    @ViewBuilder
    private func permissionFeedbackIcon(_ feedback: PermissionCheckFeedback) -> some View {
        switch feedback {
        case .idle:
            EmptyView()
        case .checking:
            ProgressView().controlSize(.small).accessibilityLabel("检查中")
        case .succeeded:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityLabel("检查完成")
        case .denied:
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
                .accessibilityLabel("未授权")
        case .failed:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
                .accessibilityLabel("检查失败")
        }
    }

    private func functionKeySelfTestFeedback(_ detail: String) -> some View {
        let presentation: (icon: String, color: Color) = switch model.functionKeySelfTestState {
        case .succeeded: ("checkmark.circle.fill", .green)
        case .timedOut: ("exclamationmark.triangle.fill", .orange)
        case .waiting: ("keyboard", .blue)
        case .idle: ("info.circle", .secondary)
        }
        return Label(detail, systemImage: presentation.icon)
            .font(AppTypography.primary)
            .foregroundStyle(presentation.color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func settingsSection<Content: View>(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(AppTypography.sectionTitle)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(AppTypography.secondary).foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 10) { content() }
                .toggleStyle(SettingsSwitchStyle())
                .controlSize(.regular)
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
        }
    }

    private func settingsRow<Content: View>(
        title: String,
        detail: String? = nil,
        @ViewBuilder control: () -> Content
    ) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(AppTypography.primary)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(AppTypography.secondary)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            control().fixedSize(horizontal: true, vertical: false)
        }
        .frame(minHeight: 28)
    }
}
