import SwiftUI
import VoiceInputCore

private enum SettingsTypography {
    static let primary = Font.body
    static let sectionTitle = Font.headline
    static let supporting = Font.callout
    static let metadata = Font.footnote
}

struct SettingsView: View {
    @EnvironmentObject private var model: ApplicationModel
    let page: SettingsPage

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading(title: page.title, description: pageDescription)
                pageContent
            }
            .padding(42)
            .padding(.bottom, 120)
            .frame(maxWidth: 920, minHeight: 650, alignment: .topLeading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $model.isShortcutSheetPresented) {
            ShortcutCaptureSheet().environmentObject(model)
        }
    }

    private var pageDescription: String {
        switch page {
        case .models: "配置语音识别与轻量改写模型。"
        case .input: "调整录音反馈、语法校验和全局录音快捷键。"
        case .privacy: "控制本地历史并了解云端数据处理方式。"
        case .system: "管理系统启动、权限、版本和诊断。"
        }
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .models:
            modelSettings
        case .input:
            inputPreferenceSettings
            shortcutSettings
        case .privacy:
            historySettings
            cloudProcessingSettings
        case .system:
            systemSettings
            permissionSettings
            aboutApplicationSettings
            diagnosticSettings
        }
    }

    private var modelSettings: some View {
        settingsSection(title: "模型配置", subtitle: "两个阶段分别保存；修改一个阶段不会覆盖另一个阶段。验证只检查当前填写内容，不会自动保存。") {
            HStack {
                Label(
                    model.isModelConfigurationComplete ? "配置完整" : "待配置",
                    systemImage: model.isModelConfigurationComplete ? "checkmark.shield.fill" : "exclamationmark.shield"
                )
                .font(SettingsTypography.metadata.weight(.medium))
                .foregroundStyle(model.isModelConfigurationComplete ? Color.green : Color.orange)
                Spacer()
                Text("验证连接会发起最小真实请求")
                    .font(SettingsTypography.metadata).foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Label(model.modelConfigurationFilePath, systemImage: "doc.text")
                    .font(SettingsTypography.metadata.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityLabel("模型配置文件 \(model.modelConfigurationFilePath)")
                Spacer()
                Button("在 Finder 中显示") { model.openModelConfigurationInFinder() }
                    .font(SettingsTypography.metadata)
                    .buttonStyle(.plain)
            }

            modelStages
        }
    }

    private var modelStages: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 14) {
                modelStageCard(.asr)
                Image(systemName: "arrow.right")
                    .foregroundStyle(.secondary)
                    .padding(.top, 48)
                modelStageCard(.rewrite)
            }
            .frame(minWidth: 620)

            VStack(spacing: 12) {
                modelStageCard(.asr)
                Image(systemName: "arrow.down")
                    .foregroundStyle(.secondary)
                modelStageCard(.rewrite)
            }
        }
    }

    private func modelStageCard(_ stage: ModelStage) -> some View {
        let isASR = stage == .asr
        let hasKey = isASR ? model.hasASRAPIKey : model.hasRewriteAPIKey
        let pendingKey = isASR ? model.pendingASRAPIKey : model.pendingRewriteAPIKey
        let hasDraftKey = !pendingKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let validationState = model.validationState(for: stage)
        let isDirty = model.isModelConfigurationDirty(stage)
        let provider = isASR ? model.draftASR.provider : model.draftRewrite.provider
        let modelID = isASR ? model.draftASR.rawValue : model.draftRewrite.rawValue
        let statusTitle = isDirty ? "有未保存更改" : (hasKey ? "已保存" : "未配置")
        let statusIcon = isDirty ? "circle.dashed" : (hasKey ? "checkmark.circle.fill" : "key")
        let statusColor = isDirty ? Color.orange : (hasKey ? Color.green : Color.secondary)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Text(isASR ? "1" : "2")
                    .font(SettingsTypography.metadata.weight(.bold)).foregroundStyle(.blue)
                    .frame(width: 25, height: 25)
                    .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(isASR ? "阶段 1 · ASR 模型" : "阶段 2 · 改写模型")
                        .font(SettingsTypography.primary.weight(.semibold))
                    Text(isASR ? "音频 → 原声转写" : "原声转写 → 轻量改写")
                        .font(SettingsTypography.supporting).foregroundStyle(.secondary)
                }
                Spacer()
                Label(
                    statusTitle,
                    systemImage: statusIcon
                )
                .font(SettingsTypography.metadata.weight(.medium))
                .foregroundStyle(statusColor)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("模型").font(SettingsTypography.metadata.weight(.semibold)).foregroundStyle(.secondary)
                if isASR {
                    Picker("ASR 模型", selection: asrModelBinding) {
                        ForEach(ASRModel.supportedLiveInputCases) { value in
                            Text(value.selectionLabel).tag(value)
                        }
                    }
                    .labelsHidden()
                    .accessibilityLabel("ASR 模型")
                } else {
                    Picker("改写模型", selection: rewriteModelBinding) {
                        ForEach(RewriteModel.allCases) { value in Text(value.selectionLabel).tag(value) }
                    }
                    .labelsHidden().accessibilityLabel("改写模型")
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Base URL").font(SettingsTypography.metadata.weight(.semibold)).foregroundStyle(.secondary)
                TextField("https:// 或 wss://", text: endpointBinding(stage))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("\(stage.title) Base URL")
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("API Key").font(SettingsTypography.metadata.weight(.semibold)).foregroundStyle(.secondary)
                SecureField("输入 API Key", text: apiKeyBinding(stage))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("\(stage.title) API Key")
                if isASR, model.draftASR == .doubaoSeedASRRealtime {
                    Text("填写火山引擎控制台的 API Key，并确保已开通小时版资源 volc.seedasr.sauc.duration。")
                        .font(SettingsTypography.metadata)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Label(
                        hasDraftKey ? (isDirty ? "已填写，尚未保存" : "已保存到本地配置") : "未配置",
                        systemImage: hasDraftKey ? "checkmark.circle.fill" : "key"
                    )
                        .font(SettingsTypography.metadata)
                        .foregroundStyle(hasDraftKey ? Color.green : Color.secondary)
                    Spacer()
                    if hasKey, !isDirty {
                        Button("移除密钥") { model.removeCredential(stage) }
                            .font(SettingsTypography.metadata)
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                    }
                }
            }

            if let error = model.modelConfigurationErrors[stage] {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(SettingsTypography.metadata).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .center, spacing: 8) {
                Button(validationButtonTitle(validationState)) { model.validateConnection(stage) }
                    .buttonStyle(.bordered)
                    .disabled(validationState.isValidating)
                    .accessibilityLabel("验证\(stage.title)连接")
                Button(isASR ? "保存 ASR 配置" : "保存改写配置") {
                    model.saveModelConfiguration(stage)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isDirty)
                .accessibilityLabel(isASR ? "保存 ASR 配置" : "保存改写配置")
            }

            validationFeedback(validationState)

            HStack {
                Text(provider).font(SettingsTypography.metadata).foregroundStyle(.secondary)
                Spacer()
                Text(modelID).font(SettingsTypography.metadata.monospaced()).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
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

    private var asrModelBinding: Binding<ASRModel> {
        Binding(
            get: { model.draftASR },
            set: { model.selectASRModel($0) }
        )
    }

    private var rewriteModelBinding: Binding<RewriteModel> {
        Binding(
            get: { model.draftRewrite },
            set: { model.selectRewriteModel($0) }
        )
    }

    private func validationButtonTitle(_ state: ModelConnectionValidationState) -> String {
        switch state {
        case .failed: "重新验证"
        case .validating: "正在验证"
        default: "验证连接"
        }
    }

    @ViewBuilder
    private func validationFeedback(_ state: ModelConnectionValidationState) -> some View {
        switch state {
        case .idle:
            Text("尚未验证")
                .font(SettingsTypography.metadata).foregroundStyle(.secondary)
        case .validating:
            ProgressView()
                .controlSize(.small)
            Text("正在连接模型服务")
                .font(SettingsTypography.metadata).foregroundStyle(.secondary)
        case .succeeded:
            Label("连接可用", systemImage: "checkmark.circle.fill")
                .font(SettingsTypography.metadata).foregroundStyle(.green)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(SettingsTypography.metadata).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var inputPreferenceSettings: some View {
        settingsSection(title: "输入偏好", subtitle: "调整最终输出和录音时的本地反馈。") {
            settingsRow(title: "音量反馈灵敏度", detail: "只调整波形显示，不影响语音识别") {
                Picker("音量反馈灵敏度", selection: Binding(
                    get: { model.productPreferences.waveformSensitivity },
                    set: { model.setWaveformSensitivity($0) }
                )) {
                    ForEach(WaveformSensitivity.allCases) { sensitivity in
                        Text(sensitivity.displayName).tag(sensitivity)
                    }
                }
                .labelsHidden()
                .frame(width: 150)
                .accessibilityLabel("音量反馈灵敏度")
            }
            Divider()
            settingsRow(title: "语法校验", detail: "修正明显语病和标点，保留原意、数字、否定和专有名词") {
                Toggle("语法校验", isOn: Binding(
                    get: { model.productPreferences.grammarValidationEnabled },
                    set: { model.setGrammarValidationEnabled($0) }
                ))
                .labelsHidden().accessibilityLabel("语法校验")
            }
        }
    }

    private var historySettings: some View {
        settingsSection(title: "历史记录", subtitle: "输入结果由你决定是否保存在本机。") {
            settingsRow(title: "完整本地历史", detail: "默认关闭；最近一次结果仅在当前进程保留") {
                Toggle("完整本地历史", isOn: Binding(
                    get: { model.productPreferences.historyEnabled },
                    set: { model.setHistoryEnabled($0) }
                ))
                .labelsHidden().accessibilityLabel("完整本地历史")
            }
        }
    }

    private var cloudProcessingSettings: some View {
        settingsSection(title: "云端处理", subtitle: "两阶段处理只在你主动完成一次录音后发生。") {
            settingsRow(title: "云端处理", detail: "音频用于语音识别，原声转写用于轻量改写") {
                Label("处理完成即删除", systemImage: "checkmark.shield")
                    .font(SettingsTypography.metadata).foregroundStyle(.green)
            }
        }
    }

    private var shortcutSettings: some View {
        settingsSection(title: "快捷键", subtitle: "保存后立即重新注册全局快捷键。") {
            settingsRow(title: "录音快捷键", detail: model.shortcutConfiguration.displayName) {
                Button("更改快捷键") { model.beginShortcutCapture() }
            }
            Divider()
            settingsRow(title: "触发方式", detail: model.effectiveShortcutMode.displayName) {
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
                Label("Fn 固定为按一次开始、再按一次结束", systemImage: "info.circle")
                    .font(SettingsTypography.supporting)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Fn 固定为按键切换，按一次开始，再按一次结束")
            }
            if model.shouldShowShortcutRestartNotice {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Label(model.shortcutRestartNoticeMessage, systemImage: "exclamationmark.circle")
                        .font(SettingsTypography.supporting)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Button(model.shortcutRestartActionTitle) {
                        model.restartApplication()
                    }
                    .font(SettingsTypography.supporting)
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
                        .font(SettingsTypography.supporting).foregroundStyle(.orange)
                    Spacer()
                    if model.isShortcutAccessibilityPermissionRequired {
                        Button("授权辅助功能") {
                            model.requestShortcutAccessibilityPermission()
                        }
                        .font(SettingsTypography.supporting)
                    }
                }
            }
        }
    }

    private var systemSettings: some View {
        settingsSection(title: "系统", subtitle: "状态直接来自 macOS 登录项服务。") {
            settingsRow(title: "开机时自动启动", detail: model.launchAtLoginState.message) {
                Toggle("开机时自动启动", isOn: Binding(
                    get: { model.launchAtLoginState.isEnabled },
                    set: { model.setLaunchAtLogin($0) }
                ))
                .labelsHidden().accessibilityLabel("开机时自动启动")
            }
            if model.launchAtLoginState == .requiresApproval {
                HStack {
                    Label("macOS 要求你在登录项中确认声流。", systemImage: "exclamationmark.circle")
                        .font(SettingsTypography.supporting).foregroundStyle(.orange)
                    Spacer()
                    Button("打开登录项设置") { model.openLoginItemSettings() }
                }
            }
        }
    }

    private var applicationVersion: ApplicationVersion {
        ApplicationVersion(infoDictionary: Bundle.main.infoDictionary)
    }

    private var aboutApplicationSettings: some View {
        settingsSection(title: "声流", subtitle: "在任意文本框中，把自然口述变成可直接使用的文字。") {
            settingsRow(title: "版本", detail: "当前安装版本与构建号") {
                Text(applicationVersion.displayName)
                    .font(SettingsTypography.metadata.monospaced())
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(applicationVersion.accessibilityDescription)
        }
    }

    private var diagnosticSettings: some View {
        settingsSection(title: "诊断", subtitle: "记录处理阶段、事件、耗时和脱敏错误；不记录 API Key、音频或输入正文。") {
            settingsRow(title: "诊断日志", detail: model.diagnosticLogFilePath) {
                Button("在 Finder 中显示") { model.openDiagnosticLogInFinder() }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("诊断日志 \(model.diagnosticLogFilePath)")
        }
    }

    private var permissionSettings: some View {
        settingsSection(title: "权限", subtitle: "每次录音前都会重新检查，不在启动时自动弹框。") {
            settingsRow(title: "麦克风", detail: model.microphoneState.title) {
                Button(model.microphoneState == .authorized ? "重新检查" : permissionButtonTitle) {
                    if model.microphoneState == .authorized { model.refreshSystemStates() }
                    else { model.performMicrophoneAction() }
                }
            }
            Divider()
            settingsRow(
                title: "辅助功能",
                detail: model.accessibilityPermissionDetail
            ) {
                Button(model.accessibilityPermissionActionTitle) {
                    model.performAccessibilityPermissionAction()
                }
                .disabled(model.isAccessibilityPermissionActionDisabled)
                .accessibilityLabel(
                    "辅助功能，\(model.accessibilityPermissionDetail)，\(model.accessibilityPermissionActionTitle)"
                )
            }
        }
    }

    private var permissionButtonTitle: String {
        model.microphoneState == .notDetermined ? "授权麦克风" : "打开系统设置"
    }

    private func settingsSection<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(SettingsTypography.sectionTitle)
                Text(subtitle).font(SettingsTypography.supporting).foregroundStyle(.secondary)
            }
            VStack(spacing: 14) { content() }
                .padding(18)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
        }
    }

    private func settingsRow<Content: View>(
        title: String,
        detail: String,
        @ViewBuilder control: () -> Content
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(SettingsTypography.primary.weight(.medium))
                Text(detail).font(SettingsTypography.supporting).foregroundStyle(.secondary)
            }
            Spacer()
            control()
        }
    }
}
