import AppKit
import Combine
import Foundation
import VoiceInputCore

enum AppPage: String, CaseIterable, Identifiable {
    case home
    case dictionary
    case history
    case models
    case input
    case privacy
    case system

    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: "主页"
        case .dictionary: "词典"
        case .history: "历史"
        case .models: "模型"
        case .input: "录音与输入"
        case .privacy: "数据与隐私"
        case .system: "系统"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .dictionary: "book.closed"
        case .history: "clock.arrow.circlepath"
        case .models: "cpu"
        case .input: "waveform"
        case .privacy: "hand.raised"
        case .system: "gearshape.2"
        }
    }
}

enum RecorderUIState: Equatable {
    case idle
    case recording
    case processing
    case cancelled
    case blocked
}

enum AccessibilityRestartAlert: String, Identifiable {
    case restartRequired
    case restartFailed

    var id: String { rawValue }
}

final class ApplicationModel: ObservableObject, @unchecked Sendable {
    @Published var selectedPage: AppPage? = .home
    @Published var draftASR: ASRModel
    @Published var draftRewrite: RewriteModel
    @Published var draftEndpoints: ModelEndpointConfiguration
    @Published var pendingASRAPIKey = ""
    @Published var pendingRewriteAPIKey = ""
    @Published private(set) var hasASRAPIKey: Bool
    @Published private(set) var hasRewriteAPIKey: Bool
    @Published var modelConfigurationErrors: [ModelStage: String] = [:]
    @Published private(set) var modelValidationStates: [ModelStage: ModelConnectionValidationState] = [
        .asr: .idle,
        .rewrite: .idle,
    ]
    @Published private(set) var savedConfiguration: ModelConfiguration
    @Published private(set) var savedEndpoints: ModelEndpointConfiguration
    @Published private(set) var productPreferences: ProductPreferences
    @Published private(set) var microphoneState: MicrophonePermissionState
    @Published private(set) var launchAtLoginState: LaunchAtLoginState
    @Published private(set) var recorderState: RecorderUIState = .idle {
        didSet { synchronizeRecordingEscapeMonitor() }
    }
    @Published private(set) var audioLevel: Double = 0.04
    @Published private(set) var audioLevels: [Double] = []
    @Published private(set) var elapsedSeconds = 0
    @Published private(set) var liveTranscript = ""
    @Published private(set) var grammarStatus = ""
    @Published private(set) var recorderStatusMessage = ""
    @Published private(set) var shortcutConfiguration: ShortcutConfiguration
    @Published var shortcutMode: ShortcutMode
    @Published var isShortcutSheetPresented = false
    @Published var feedbackMessage = ""
    @Published var shortcutError = ""
    @Published private(set) var isShortcutAccessibilityPermissionRequired = false
    @Published private(set) var isAccessibilityAuthorized: Bool
    @Published private(set) var accessibilityRestartState: AccessibilityPermissionRestartState
    @Published var accessibilityRestartAlert: AccessibilityRestartAlert?
    @Published var historyUsingRaw = false
    @Published var isOriginalExpanded = true
    @Published var isUndoConfirmationPresented = false
    @Published private(set) var historyEntries: [LastInputResult] = []
    @Published private(set) var lastInput: LastInputResult?
    @Published private(set) var todayGeneratedCharacterCount = 0

    var effectiveShortcutMode: ShortcutMode {
        shortcutConfiguration.effectiveMode(configuredMode: shortcutMode)
    }

    private let localModelStore: LocalModelConfigurationStore
    private let historyStore: LocalInputHistoryStore
    private let statisticsStore: LocalDailyCharacterStatisticsStore
    private let connectionValidator: ModelConnectionValidating
    private let preferenceStore: ProductPreferencesStore
    private let shortcutStore: ShortcutConfigurationStore
    private let microphoneClient: MicrophonePermissionClient
    private let launchClient: LaunchAtLoginClient
    private let relaunchClient: ApplicationRelaunchClient
    private let recorder: AudioRecorder
    private let hotKey: GlobalHotKeyController
    private let recordingEscapeMonitor: RecordingEscapeMonitor
    private let textInputClient: CrossApplicationTextInputClient
    private let diagnosticLog: DiagnosticLog
    private let rewriteClient: RewriteClient
    private var asrClient: RealtimeASRClient?
    private var processingTask: Task<Void, Never>?
    private var shortcutMachine = ShortcutStateMachine()
    private var capturedTextInputTarget: CapturedTextInputTarget?
    private var waveform = WaveformBuffer(capacity: 32)
    private var timer: Timer?
    private var waveformPreviewTimer: Timer?
    private var historyExpiryTask: Task<Void, Never>?
    private var validationTasks: [ModelStage: Task<Void, Never>] = [:]
    private var validationTokens: [ModelStage: UUID] = [:]
    private var savedASRAPIKey = ""
    private var savedRewriteAPIKey = ""
    private var persistedHistoryIDs: Set<UUID> = []
    private var displayedStatisticsDayKey = DailyCharacterDay.key(for: Date())
    private var hasPreparedForTermination = false
    private var hasRequestedApplicationTermination = false
    private var accessibilityRestartEscapeMonitor: Any?
    private var accessibilityRestartCoordinator: AccessibilityPermissionRestartCoordinator
    private var isQASimulatedRecording = false
    private let isWaveformPreviewMode = ProcessInfo.processInfo.arguments.contains("--waveform-preview")
    private let isQACompletionMode = ProcessInfo.processInfo.arguments.contains("--qa-complete-input")
    private let shouldPersistQACompletion = ProcessInfo.processInfo.arguments.contains("--qa-persist-history")
    private let qaSimulatedInputConfiguration = QASimulatedInputConfiguration(
        arguments: ProcessInfo.processInfo.arguments
    )
    private let qaLiveTranscript: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--qa-live-transcript"), arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }()

    init(
        localModelStore: LocalModelConfigurationStore = LocalModelConfigurationStore.forCurrentProcess(),
        historyStore: LocalInputHistoryStore = LocalInputHistoryStore.forCurrentProcess(),
        statisticsStore: LocalDailyCharacterStatisticsStore = LocalDailyCharacterStatisticsStore.forCurrentProcess(),
        connectionValidator: ModelConnectionValidating = ModelConnectionValidator(),
        preferenceStore: ProductPreferencesStore = ProductPreferencesStore.forCurrentProcess(),
        shortcutStore: ShortcutConfigurationStore = ShortcutConfigurationStore.forCurrentProcess(),
        microphoneClient: MicrophonePermissionClient = MicrophonePermissionClient(),
        launchClient: LaunchAtLoginClient = LaunchAtLoginClient(),
        relaunchClient: ApplicationRelaunchClient = ApplicationRelaunchClient(),
        recorder: AudioRecorder = AudioRecorder(),
        hotKey: GlobalHotKeyController = GlobalHotKeyController(),
        recordingEscapeMonitor: RecordingEscapeMonitor = RecordingEscapeMonitor(),
        textInputClient: CrossApplicationTextInputClient = CrossApplicationTextInputClient(),
        diagnosticLog: DiagnosticLog = .shared
    ) {
        self.localModelStore = localModelStore
        self.historyStore = historyStore
        self.statisticsStore = statisticsStore
        self.connectionValidator = connectionValidator
        self.preferenceStore = preferenceStore
        self.shortcutStore = shortcutStore
        self.microphoneClient = microphoneClient
        self.launchClient = launchClient
        self.relaunchClient = relaunchClient
        self.recorder = recorder
        self.hotKey = hotKey
        self.recordingEscapeMonitor = recordingEscapeMonitor
        self.textInputClient = textInputClient
        self.diagnosticLog = diagnosticLog
        self.rewriteClient = RewriteClient(diagnosticLog: diagnosticLog)

        var localConfiguration: LocalModelConfiguration
        do {
            localConfiguration = try localModelStore.load()
            if let normalizedBaseURL = try? ModelValidationRequestBuilder.normalizedASRBaseURL(
                baseURL: localConfiguration.asr.baseURL,
                modelID: localConfiguration.asr.model.rawValue
            ), normalizedBaseURL != localConfiguration.asr.baseURL {
                localConfiguration.asr.baseURL = normalizedBaseURL
                do {
                    try localModelStore.save(localConfiguration)
                    diagnosticLog.write(
                        .info,
                        component: "configuration",
                        event: "asr_endpoint.migrated",
                        metadata: ["model": localConfiguration.asr.model.rawValue]
                    )
                } catch {
                    diagnosticLog.write(
                        .warning,
                        component: "configuration",
                        event: "asr_endpoint.migration_save_failed",
                        metadata: ["error_category": Self.errorCategory(error)]
                    )
                }
            }
        } catch {
            localConfiguration = .default
            diagnosticLog.write(
                .error,
                component: "configuration",
                event: "load.failed",
                metadata: ["error_category": Self.errorCategory(error)]
            )
        }
        let configuration = localConfiguration.modelConfiguration()
        let endpoints = localConfiguration.endpointConfiguration()
        savedConfiguration = configuration
        draftASR = configuration.asr
        draftRewrite = configuration.rewrite
        savedEndpoints = endpoints
        draftEndpoints = endpoints
        pendingASRAPIKey = localConfiguration.asr.apiKey
        pendingRewriteAPIKey = localConfiguration.rewrite.apiKey
        savedASRAPIKey = localConfiguration.asr.apiKey
        savedRewriteAPIKey = localConfiguration.rewrite.apiKey
        hasASRAPIKey = !localConfiguration.asr.apiKey.isEmpty
        hasRewriteAPIKey = !localConfiguration.rewrite.apiKey.isEmpty
        productPreferences = preferenceStore.load()
        let persistedHistory = LegacySyntheticHistoryPolicy.visibleEntries((try? historyStore.load()) ?? [])
        historyEntries = persistedHistory
        lastInput = persistedHistory.first
        persistedHistoryIDs = Set(persistedHistory.map(\.id))
        do {
            todayGeneratedCharacterCount = try statisticsStore.total()
        } catch {
            todayGeneratedCharacterCount = 0
            diagnosticLog.write(
                .error,
                component: "daily_statistics",
                event: "load.failed",
                metadata: ["error_category": Self.errorCategory(error)]
            )
        }
        microphoneState = microphoneClient.currentState()
        launchAtLoginState = launchClient.currentState()
        let initialAccessibilityAuthorization = textInputClient.isAccessibilityAuthorized
        isAccessibilityAuthorized = initialAccessibilityAuthorization
        accessibilityRestartCoordinator = AccessibilityPermissionRestartCoordinator(
            isAuthorized: initialAccessibilityAuthorization
        )
        accessibilityRestartState = accessibilityRestartCoordinator.state
        let loadedShortcutConfiguration = shortcutStore.loadConfiguration()
        shortcutConfiguration = loadedShortcutConfiguration
        let storedShortcutMode = shortcutStore.loadMode()
        if loadedShortcutConfiguration.isStandaloneFunctionKey, storedShortcutMode != .toggle {
            shortcutMode = .toggle
            shortcutStore.save(mode: .toggle)
        } else {
            shortcutMode = storedShortcutMode
        }

        diagnosticLog.write(
            .info,
            component: "app",
            event: "started",
            metadata: [
                "asr_model": localConfiguration.asr.model.rawValue,
                "rewrite_model": localConfiguration.rewrite.model.rawValue,
                "asr_configured": String(!localConfiguration.asr.apiKey.isEmpty),
                "rewrite_configured": String(!localConfiguration.rewrite.apiKey.isEmpty),
            ]
        )

        recorder.onLevel = { [weak self] level in self?.appendAudioLevel(level) }
        recorder.onPCMData = { [weak self] data in self?.asrClient?.append(data) }
        hotKey.onEvent = { [weak self] event in
            DispatchQueue.main.async { self?.handleShortcut(event) }
        }
        recordingEscapeMonitor.onEscape = { [weak self] in
            DispatchQueue.main.async { self?.handleEscape() }
        }
        accessibilityRestartEscapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, self?.accessibilityRestartAlert != nil else { return event }
            self?.deferAccessibilityRestart()
            return nil
        }
        do {
            try hotKey.register(shortcutConfiguration)
            isShortcutAccessibilityPermissionRequired = false
        } catch GlobalHotKeyError.accessibilityPermissionRequired {
            isShortcutAccessibilityPermissionRequired = true
            shortcutError = GlobalHotKeyError.accessibilityPermissionRequired.localizedDescription
        } catch {
            shortcutError = error.localizedDescription
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationWillTerminate),
            name: NSApplication.willTerminateNotification,
            object: nil
        )
        if let qaSimulatedInputConfiguration {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.runQASimulatedShortcutSequence(qaSimulatedInputConfiguration)
            }
        } else if isWaveformPreviewMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.startWaveformPreview()
            }
        }
        if isQACompletionMode,
           historyStore.fileURL != LocalInputHistoryStore.productionFileURL {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self else { return }
                self.commitCompletedInput(.qaCompletion, persistOverride: self.shouldPersistQACompletion)
                self.showFeedback("QA 最终输入已写入历史")
            }
        } else if isQACompletionMode {
            diagnosticLog.write(
                .warning,
                component: "history",
                event: "qa_completion.ignored_production_path"
            )
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        prepareForTermination()
    }

    func prepareForTermination() {
        guard !hasPreparedForTermination else { return }
        hasPreparedForTermination = true
        timer?.invalidate()
        timer = nil
        waveformPreviewTimer?.invalidate()
        waveformPreviewTimer = nil
        historyExpiryTask?.cancel()
        validationTasks.values.forEach { $0.cancel() }
        processingTask?.cancel()
        processingTask = nil
        asrClient?.cancel()
        asrClient = nil
        recorder.stop()
        capturedTextInputTarget = nil
        recordingEscapeMonitor.onEscape = nil
        recordingEscapeMonitor.stop()
        if let accessibilityRestartEscapeMonitor {
            NSEvent.removeMonitor(accessibilityRestartEscapeMonitor)
            self.accessibilityRestartEscapeMonitor = nil
        }
        hotKey.onEvent = nil
        hotKey.unregister()
        _ = shortcutMachine.cancel()
    }

    func quitApplication() {
        guard !hasRequestedApplicationTermination else { return }
        hasRequestedApplicationTermination = true
        prepareForTermination()
        DispatchQueue.main.async {
            NSApplication.shared.terminate(nil)
        }
    }

    @objc private func applicationDidBecomeActive() {
        refreshSystemStates()
        refreshDailyCharacterStatistics()
    }

    @objc private func applicationWillTerminate() {
        prepareForTermination()
    }

    func refreshSystemStates() {
        microphoneState = microphoneClient.currentState()
        launchAtLoginState = launchClient.currentState()
        refreshAccessibilityStateAndShortcut()
        if !isWaveformPreviewMode,
           !MicrophoneGate.canStartRecording(microphoneState),
           recorderState == .recording {
            cancelRecording()
        }
    }

    func refreshDailyCharacterStatistics(now: Date = Date()) {
        let currentDayKey = DailyCharacterDay.key(for: now)
        let didChangeDay = currentDayKey != displayedStatisticsDayKey
        displayedStatisticsDayKey = currentDayKey
        do {
            todayGeneratedCharacterCount = try statisticsStore.total(for: now)
        } catch {
            if didChangeDay { todayGeneratedCharacterCount = 0 }
            diagnosticLog.write(
                .error,
                component: "daily_statistics",
                event: "load.failed",
                metadata: ["error_category": Self.errorCategory(error)]
            )
        }
    }

    func saveModelConfiguration(_ stage: ModelStage) {
        modelConfigurationErrors.removeValue(forKey: stage)
        let rawBaseURL = (stage == .asr ? draftEndpoints.asrBaseURL : draftEndpoints.rewriteBaseURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = (stage == .asr ? pendingASRAPIKey : pendingRewriteAPIKey)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var normalizedBaseURL = rawBaseURL
        if stage == .asr {
            guard URLComponents(string: rawBaseURL)?.scheme?.lowercased() == "wss",
                  ModelEndpointConfiguration.isValidBaseURL(rawBaseURL) else {
                modelConfigurationErrors[stage] = "ASR 需要 wss 地址"
                showFeedback("请检查 ASR 连接配置")
                return
            }
            do {
                normalizedBaseURL = try ModelValidationRequestBuilder.normalizedASRBaseURL(
                    baseURL: rawBaseURL,
                    modelID: draftASR.rawValue
                )
            } catch {
                modelConfigurationErrors[stage] = error.localizedDescription
                showFeedback("请检查 ASR 连接配置")
                return
            }
        } else if URLComponents(string: rawBaseURL)?.scheme?.lowercased() != "https"
                    || !ModelEndpointConfiguration.isValidBaseURL(rawBaseURL) {
            modelConfigurationErrors[stage] = "改写模型需要 https 地址"
            showFeedback("请检查改写连接配置")
            return
        }
        guard !apiKey.isEmpty else {
            modelConfigurationErrors[stage] = "请填写 API Key"
            showFeedback("请检查\(stage.title)连接配置")
            return
        }

        do {
            let persistedConfiguration: LocalModelConfiguration
            if stage == .asr {
                persistedConfiguration = try localModelStore.save(asr: ASRModelConnectionConfiguration(
                    model: draftASR,
                    baseURL: normalizedBaseURL,
                    apiKey: apiKey
                ))
            } else {
                persistedConfiguration = try localModelStore.save(rewrite: RewriteModelConnectionConfiguration(
                    model: draftRewrite,
                    baseURL: normalizedBaseURL,
                    apiKey: apiKey
                ))
            }
            applyPersistedModelConfiguration(persistedConfiguration, for: stage, resetDraft: true)
            invalidateValidation(stage)
            showFeedback("\(stage.title)配置已保存，下一次输入生效")
            diagnosticLog.write(
                .info,
                component: "configuration",
                event: "stage_save.succeeded",
                metadata: [
                    "stage": stage.rawValue,
                    "model": stage == .asr ? draftASR.rawValue : draftRewrite.rawValue,
                ]
            )
        } catch {
            showFeedback("保存失败：\(error.localizedDescription)")
            diagnosticLog.write(
                .error,
                component: "configuration",
                event: "stage_save.failed",
                metadata: [
                    "stage": stage.rawValue,
                    "error_category": Self.errorCategory(error),
                ]
            )
        }
    }

    func isModelConfigurationDirty(_ stage: ModelStage) -> Bool {
        if stage == .asr {
            return draftASR != savedConfiguration.asr
                || draftEndpoints.asrBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) != savedEndpoints.asrBaseURL
                || pendingASRAPIKey.trimmingCharacters(in: .whitespacesAndNewlines) != savedASRAPIKey
        }
        return draftRewrite != savedConfiguration.rewrite
            || draftEndpoints.rewriteBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) != savedEndpoints.rewriteBaseURL
            || pendingRewriteAPIKey.trimmingCharacters(in: .whitespacesAndNewlines) != savedRewriteAPIKey
    }

    var isModelConfigurationComplete: Bool {
        hasASRAPIKey && hasRewriteAPIKey
            && ModelEndpointConfiguration.isValidBaseURL(savedEndpoints.asrBaseURL)
            && ModelEndpointConfiguration.isValidBaseURL(savedEndpoints.rewriteBaseURL)
    }

    func removeCredential(_ stage: ModelStage) {
        do {
            applyPersistedModelConfiguration(
                try localModelStore.removeAPIKey(for: stage),
                for: stage,
                resetDraft: false
            )
            if stage == .asr { pendingASRAPIKey = "" }
            else { pendingRewriteAPIKey = "" }
            invalidateValidation(stage)
            showFeedback("\(stage.title) API Key 已移除")
        } catch {
            showFeedback(error.localizedDescription)
        }
    }

    var modelConfigurationFilePath: String {
        localModelStore.fileURL.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    func openModelConfigurationInFinder() {
        guard FileManager.default.fileExists(atPath: localModelStore.fileURL.path) else {
            showFeedback("请先保存模型配置")
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([localModelStore.fileURL])
    }

    var diagnosticLogFilePath: String {
        diagnosticLog.fileURL.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    func openDiagnosticLogInFinder() {
        diagnosticLog.write(.info, component: "app", event: "diagnostic_log.open_requested")
        NSWorkspace.shared.activateFileViewerSelecting([diagnosticLog.fileURL])
    }

    func modelConfigurationDidChange(_ stage: ModelStage) {
        modelConfigurationErrors.removeValue(forKey: stage)
        invalidateValidation(stage)
    }

    func selectASRModel(_ model: ASRModel) {
        let current = ASRModelConnectionConfiguration(
            model: draftASR,
            baseURL: draftEndpoints.asrBaseURL,
            apiKey: pendingASRAPIKey
        )
        let switched = ASRModelSwitchPolicy.switching(from: current, to: model)
        draftASR = switched.model
        draftEndpoints.asrBaseURL = switched.baseURL
        pendingASRAPIKey = switched.apiKey
        modelConfigurationDidChange(.asr)
    }

    func selectRewriteModel(_ model: RewriteModel) {
        let saved = RewriteModelConnectionConfiguration(
            model: savedConfiguration.rewrite,
            baseURL: savedEndpoints.rewriteBaseURL,
            apiKey: savedRewriteAPIKey
        )
        let selected = RewriteModelSwitchPolicy.configuration(selecting: model, saved: saved)
        draftRewrite = selected.model
        draftEndpoints.rewriteBaseURL = selected.baseURL
        pendingRewriteAPIKey = selected.apiKey
        modelConfigurationDidChange(.rewrite)
    }

    func validationState(for stage: ModelStage) -> ModelConnectionValidationState {
        modelValidationStates[stage] ?? .idle
    }

    func validateConnection(_ stage: ModelStage) {
        let baseURL = stage == .asr ? draftEndpoints.asrBaseURL : draftEndpoints.rewriteBaseURL
        let modelID = stage == .asr ? draftASR.rawValue : draftRewrite.rawValue
        let apiKey = stage == .asr ? pendingASRAPIKey : pendingRewriteAPIKey

        do {
            if stage == .asr {
                _ = try ModelValidationRequestBuilder.asrRequest(
                    baseURL: baseURL,
                    model: draftASR,
                    apiKey: apiKey
                )
            } else {
                _ = try ModelValidationRequestBuilder.rewriteRequest(
                    baseURL: baseURL,
                    model: draftRewrite,
                    apiKey: apiKey
                )
            }
        } catch {
            modelConfigurationErrors[stage] = error.localizedDescription
            modelValidationStates[stage] = .failed(error.localizedDescription)
            return
        }

        validationTasks[stage]?.cancel()
        let token = UUID()
        validationTokens[stage] = token
        modelConfigurationErrors.removeValue(forKey: stage)
        modelValidationStates[stage] = .validating
        diagnosticLog.write(
            .info,
            component: "validation",
            event: "request.started",
            metadata: ["stage": stage.rawValue, "model": modelID]
        )
        validationTasks[stage] = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await connectionValidator.validate(
                    stage: stage,
                    baseURL: baseURL,
                    modelID: modelID,
                    apiKey: apiKey
                )
                guard validationTokens[stage] == token else { return }
                modelValidationStates[stage] = .succeeded
                diagnosticLog.write(
                    .info,
                    component: "validation",
                    event: "request.succeeded",
                    metadata: ["stage": stage.rawValue, "model": modelID]
                )
            } catch is CancellationError {
                return
            } catch {
                guard validationTokens[stage] == token else { return }
                modelValidationStates[stage] = .failed(error.localizedDescription)
                diagnosticLog.write(
                    .error,
                    component: "validation",
                    event: "request.failed",
                    metadata: [
                        "stage": stage.rawValue,
                        "model": modelID,
                        "error_category": Self.errorCategory(error),
                    ]
                )
            }
        }
    }

    func selectWritingMode(_ mode: WritingMode) {
        productPreferences.writingMode = mode
        preferenceStore.save(productPreferences)
        showFeedback("已切换到\(mode.displayName)")
    }

    func setHistoryEnabled(_ enabled: Bool) {
        productPreferences.historyEnabled = enabled
        preferenceStore.save(productPreferences)
        showFeedback(enabled ? "完整本地历史已开启" : "完整本地历史已关闭")
    }

    func setGrammarValidationEnabled(_ enabled: Bool) {
        productPreferences.grammarValidationEnabled = enabled
        preferenceStore.save(productPreferences)
        showFeedback(enabled ? "语法校验已开启" : "语法校验已关闭")
    }

    func setWaveformSensitivity(_ sensitivity: WaveformSensitivity) {
        productPreferences.waveformSensitivity = sensitivity
        preferenceStore.save(productPreferences)
        showFeedback("音量反馈灵敏度已设为\(sensitivity.displayName)")
    }

    func selectHistoryEntry(_ id: UUID) {
        guard let entry = historyEntries.first(where: { $0.id == id }) else { return }
        lastInput = entry
        historyUsingRaw = productPreferences.writingMode == .verbatim
        isOriginalExpanded = true
    }

    func isHistoryEntryPersisted(_ id: UUID) -> Bool {
        persistedHistoryIDs.contains(id)
    }

    @discardableResult
    func addDictionaryWord(_ word: String) -> String? {
        do {
            try productPreferences.addDictionaryWord(word)
            preferenceStore.save(productPreferences)
            showFeedback("词条已添加")
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func removeDictionaryWord(_ word: String) {
        productPreferences.removeDictionaryWord(word)
        preferenceStore.save(productPreferences)
        showFeedback("词条已删除")
    }

    func toggleHistoryVersion() {
        historyUsingRaw.toggle()
        showFeedback(historyUsingRaw ? "已恢复原声版本" : "已恢复轻量改写")
    }

    func copyHistoryResult() {
        guard let lastInput else { return }
        let value = historyUsingRaw ? lastInput.rawText : lastInput.rewrittenText
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        showFeedback("已复制当前版本")
    }

    func copyRecentInputResult() {
        guard let lastInput else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lastInput.rewrittenText, forType: .string)
        showFeedback("已复制最终文字")
    }

    func showRecentInputInHistory() {
        guard lastInput != nil else { return }
        historyUsingRaw = false
        isOriginalExpanded = true
        selectedPage = .history
    }

    func confirmUndoHistory() {
        guard let current = lastInput else {
            isUndoConfirmationPresented = false
            return
        }
        historyExpiryTask?.cancel()
        if persistedHistoryIDs.contains(current.id) {
            do {
                try historyStore.remove(id: current.id)
            } catch {
                showFeedback("撤销失败：\(error.localizedDescription)")
                isUndoConfirmationPresented = false
                return
            }
            persistedHistoryIDs.remove(current.id)
        }
        historyEntries.removeAll { $0.id == current.id }
        lastInput = historyEntries.first
        historyUsingRaw = false
        isUndoConfirmationPresented = false
        showFeedback("本次输入已撤销")
    }

    func restoreDemoHistory() {
        commitCompletedInput(.demo, persistOverride: false)
        historyUsingRaw = false
        isOriginalExpanded = true
        showFeedback("演示内容已恢复")
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginState = launchClient.setEnabled(enabled)
        if launchAtLoginState == .enabled {
            showFeedback("开机自启已开启")
        } else if launchAtLoginState == .disabled {
            showFeedback("开机自启已关闭")
        }
    }

    func openLoginItemSettings() {
        launchClient.openSystemSettings()
    }

    func performMicrophoneAction() {
        switch MicrophoneGate.action(for: microphoneState) {
        case .requestPermission:
            microphoneClient.requestAccess { [weak self] state in
                self?.microphoneState = state
                if state == .authorized { self?.showFeedback("麦克风已授权") }
            }
        case .openSystemSettings:
            microphoneClient.openSystemSettings()
        case .startRecording:
            startRecording()
        }
    }

    func startRecording() {
        guard recorderState != .recording, recorderState != .processing else { return }
        capturedTextInputTarget = nil

        if let qaSimulatedInputConfiguration {
            startQASimulatedRecording(qaSimulatedInputConfiguration)
            return
        }

        microphoneState = microphoneClient.currentState()
        guard MicrophoneGate.canStartRecording(microphoneState) else {
            showRecorderError("请先完成麦克风授权")
            return
        }

        switch textInputClient.captureTarget() {
        case .target(let target):
            capturedTextInputTarget = target
        case .secureField:
            showRecorderError("此处不支持语音输入，请切换到普通文本框")
            return
        case .unavailable:
            capturedTextInputTarget = nil
        }

        let localConfiguration: LocalModelConfiguration
        do {
            localConfiguration = try localModelStore.load()
        } catch {
            capturedTextInputTarget = nil
            showRecorderError("模型配置无法读取，请在设置中重新保存")
            return
        }
        guard !localConfiguration.asr.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            capturedTextInputTarget = nil
            showRecorderError("请先在设置中配置 ASR 模型和 API Key")
            return
        }
        do {
            resetWaveform()
            liveTranscript = ""
            grammarStatus = ""
            recorderStatusMessage = ""
            processingTask?.cancel()
            let client = RealtimeASRClient(diagnosticLog: diagnosticLog)
            client.onTranscript = { [weak self] text in
                guard self?.recorderState == .recording else { return }
                self?.liveTranscript = text
            }
            client.onFailure = { [weak self] message in
                self?.handleRealtimeASRFailure(message)
            }
            try client.start(configuration: localConfiguration.asr)
            asrClient = client
            recorder.waveformSensitivity = productPreferences.waveformSensitivity
            try recorder.start()
            recorderState = .recording
            elapsedSeconds = 0
            startTimer()
            diagnosticLog.write(
                .info,
                component: "recorder",
                event: "recording.started",
                metadata: ["mode": productPreferences.writingMode.rawValue]
            )
        } catch {
            capturedTextInputTarget = nil
            asrClient?.cancel()
            asrClient = nil
            diagnosticLog.write(
                .error,
                component: "recorder",
                event: "recording.start_failed",
                metadata: ["error_category": Self.errorCategory(error)]
            )
            showRecorderError(error.localizedDescription)
        }
    }

    func finishRecording() {
        guard recorderState == .recording else { return }
        stopTimer()
        recorder.stop()
        resetWaveform()
        recorderState = .processing
        recorderStatusMessage = "正在完成语音识别"
        diagnosticLog.write(.info, component: "recorder", event: "recording.finish_requested")

        if isQASimulatedRecording, let qaSimulatedInputConfiguration {
            isQASimulatedRecording = false
            waveformPreviewTimer?.invalidate()
            waveformPreviewTimer = nil
            diagnosticLog.write(
                .info,
                component: "qa_simulation",
                event: "completed",
                metadata: ["characters": String(qaSimulatedInputConfiguration.text.count)]
            )
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self, self.recorderState == .processing else { return }
                self.completeRecording(
                    rawText: qaSimulatedInputConfiguration.text,
                    rewriteResult: nil,
                    didFallback: false,
                    persistOverride: false,
                    isProductionCompletion: false
                )
            }
            return
        }

        if isWaveformPreviewMode {
            waveformPreviewTimer?.invalidate()
            waveformPreviewTimer = nil
            let text = liveTranscript.isEmpty ? (qaLiveTranscript ?? "实时转写验收文本") : liveTranscript
            completeRecording(
                rawText: text,
                rewriteResult: nil,
                didFallback: false,
                persistOverride: shouldPersistQACompletion,
                isProductionCompletion: false
            )
            return
        }

        guard let client = asrClient else {
            showRecorderError("语音识别会话未建立，请重新录音")
            return
        }
        let preferences = productPreferences
        let localConfiguration = try? localModelStore.load()
        processingTask?.cancel()
        processingTask = Task { [weak self] in
            guard let self else { return }
            do {
                let rawText = try await client.finish()
                let preparedText = LeadingSpeechFillerSanitizer.sanitize(rawText)
                guard !preparedText.isEmpty else {
                    throw SpeechPipelineError.emptyASRResult
                }
                guard !Task.isCancelled else { return }
                var rewriteResult: RewriteResult?
                var didFallback = false
                if preferences.writingMode == .rewrite {
                    if let rewriteConfiguration = localConfiguration?.rewrite,
                       !rewriteConfiguration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        do {
                            DispatchQueue.main.async { [weak self] in
                                self?.recorderStatusMessage = "请稍候"
                            }
                            rewriteResult = try await self.rewriteClient.process(
                                configuration: rewriteConfiguration,
                                rawText: preparedText,
                                preferences: preferences
                            )
                        } catch {
                            didFallback = true
                            self.diagnosticLog.write(
                                .warning,
                                component: "pipeline",
                                event: "rewrite.fallback_to_raw",
                                metadata: ["error_category": Self.errorCategory(error)]
                            )
                        }
                    } else {
                        didFallback = true
                        self.diagnosticLog.write(
                            .warning,
                            component: "pipeline",
                            event: "rewrite.skipped_missing_configuration"
                        )
                    }
                }
                guard !Task.isCancelled else { return }
                DispatchQueue.main.async { [weak self] in
                    self?.completeRecording(
                        rawText: rawText,
                        preparedText: preparedText,
                        rewriteResult: rewriteResult,
                        didFallback: didFallback
                    )
                }
            } catch is CancellationError {
                return
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.diagnosticLog.write(
                        .error,
                        component: "pipeline",
                        event: "asr.failed",
                        metadata: ["error_category": Self.errorCategory(error)]
                    )
                    self?.showRecorderError(RealtimeASRClient.userFacingMessage(for: error))
                }
            }
        }
    }

    func cancelRecording() {
        stopTimer()
        recorder.stop()
        processingTask?.cancel()
        processingTask = nil
        asrClient?.cancel()
        asrClient = nil
        isQASimulatedRecording = false
        capturedTextInputTarget = nil
        resetWaveform()
        liveTranscript = ""
        diagnosticLog.write(.info, component: "recorder", event: "recording.cancelled")
        _ = shortcutMachine.cancel()
        recorderState = .cancelled
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard self?.recorderState == .cancelled else { return }
            self?.recorderState = .idle
        }
    }

    func saveShortcut(_ configuration: ShortcutConfiguration) {
        let previous = shortcutConfiguration
        do {
            try hotKey.register(configuration)
            shortcutConfiguration = configuration
            shortcutStore.save(configuration: configuration)
            if configuration.isStandaloneFunctionKey {
                shortcutMode = .toggle
                shortcutStore.save(mode: .toggle)
            }
            shortcutError = ""
            isShortcutAccessibilityPermissionRequired = false
            isShortcutSheetPresented = false
            showFeedback("快捷键已保存，下次输入生效")
        } catch GlobalHotKeyError.accessibilityPermissionRequired {
            try? hotKey.register(previous)
            isShortcutAccessibilityPermissionRequired = true
            shortcutError = GlobalHotKeyError.accessibilityPermissionRequired.localizedDescription
        } catch {
            try? hotKey.register(previous)
            isShortcutAccessibilityPermissionRequired = false
            shortcutError = error.localizedDescription
        }
    }

    func beginShortcutCapture() {
        guard !isShortcutSheetPresented else { return }
        hotKey.unregister()
        shortcutError = ""
        isShortcutAccessibilityPermissionRequired = false
        isShortcutSheetPresented = true
    }

    func cancelShortcutCapture() {
        isShortcutSheetPresented = false
        do {
            try hotKey.register(shortcutConfiguration)
            shortcutError = ""
            isShortcutAccessibilityPermissionRequired = false
        } catch GlobalHotKeyError.accessibilityPermissionRequired {
            isShortcutAccessibilityPermissionRequired = true
            shortcutError = GlobalHotKeyError.accessibilityPermissionRequired.localizedDescription
        } catch {
            isShortcutAccessibilityPermissionRequired = false
            shortcutError = error.localizedDescription
        }
    }

    func requestShortcutAccessibilityPermission() {
        let authorized = textInputClient.requestAccessibilityPermission()
        if authorized {
            refreshAccessibilityStateAndShortcut()
        } else {
            isAccessibilityAuthorized = textInputClient.isAccessibilityAuthorized
            isShortcutAccessibilityPermissionRequired = true
            shortcutError = "请在系统设置的“隐私与安全性 → 辅助功能”中允许声流，然后返回重新检查"
            textInputClient.openAccessibilitySettings()
        }
    }

    var accessibilityPermissionDetail: String {
        guard isAccessibilityAuthorized else { return "需要辅助功能权限" }
        return switch accessibilityRestartState {
        case .notRequired: "可监听 Fn 并写入其他应用"
        case .promptRequired, .pending: "已授权，等待重启"
        case .restarting: "已授权，正在重启"
        case .failed: "已授权，重启失败"
        }
    }

    var accessibilityPermissionActionTitle: String {
        guard isAccessibilityAuthorized else { return "授权辅助功能" }
        return switch accessibilityRestartState {
        case .notRequired: "重新检查"
        case .promptRequired, .pending: "立即重启"
        case .restarting: "正在重启"
        case .failed: "重试重启"
        }
    }

    var isAccessibilityPermissionActionDisabled: Bool {
        accessibilityRestartState == .restarting
    }

    var shouldShowShortcutRestartNotice: Bool {
        accessibilityRestartCoordinator.shouldShowShortcutRestartNotice(
            isStandaloneFunctionKey: shortcutConfiguration.isStandaloneFunctionKey
        )
    }

    var shortcutRestartNoticeMessage: String {
        accessibilityRestartState == .failed
            ? "未能重新打开声流，请重试；当前应用仍在运行。"
            : "辅助功能权限已开启；重启声流后 Fn 全局快捷键生效。"
    }

    var shortcutRestartActionTitle: String {
        switch accessibilityRestartState {
        case .failed: "重试重启"
        case .restarting: "正在重启"
        case .notRequired, .promptRequired, .pending: "立即重启"
        }
    }

    func performAccessibilityPermissionAction() {
        guard isAccessibilityAuthorized else {
            requestShortcutAccessibilityPermission()
            return
        }
        if accessibilityRestartState.requiresRestart {
            restartApplication()
        } else {
            refreshSystemStates()
        }
    }

    func deferAccessibilityRestart() {
        accessibilityRestartCoordinator.deferRestart()
        synchronizeAccessibilityRestartState()
        accessibilityRestartAlert = nil
    }

    func restartApplication() {
        guard accessibilityRestartCoordinator.beginRestart() == .launchApplication else { return }
        synchronizeAccessibilityRestartState()
        accessibilityRestartAlert = nil
        diagnosticLog.write(.info, component: "app", event: "relaunch.requested")
        relaunchClient.relaunchCurrentApplication { [weak self] result in
            guard let self else { return }
            switch result {
            case .success:
                let action = self.accessibilityRestartCoordinator.completeRestart(succeeded: true)
                self.synchronizeAccessibilityRestartState()
                self.diagnosticLog.write(.info, component: "app", event: "relaunch.started")
                if action == .terminateCurrentApplication {
                    self.quitApplication()
                }
            case .failure(let error):
                _ = self.accessibilityRestartCoordinator.completeRestart(succeeded: false)
                self.synchronizeAccessibilityRestartState()
                self.accessibilityRestartAlert = .restartFailed
                self.diagnosticLog.write(
                    .error,
                    component: "app",
                    event: "relaunch.failed",
                    metadata: ["error_category": Self.errorCategory(error)]
                )
            }
        }
    }

    func saveShortcutMode(_ mode: ShortcutMode) {
        let effectiveMode = shortcutConfiguration.effectiveMode(configuredMode: mode)
        shortcutMode = effectiveMode
        shortcutStore.save(mode: effectiveMode)
        showFeedback("触发方式已更新")
    }

    func handleEscape() {
        if isShortcutSheetPresented {
            cancelShortcutCapture()
        } else if recorderState == .recording {
            cancelRecording()
        }
    }

    private func synchronizeRecordingEscapeMonitor() {
        let isRecording = recorderState == .recording
        let isGlobalMonitorAvailable = recordingEscapeMonitor.setRecordingActive(isRecording)
        if isRecording, !isGlobalMonitorAvailable {
            diagnosticLog.write(
                .warning,
                component: "recorder",
                event: "escape_global_monitor.unavailable"
            )
        }
    }

    private func handleShortcut(_ event: ShortcutEvent) {
        let action = shortcutMachine.handle(event, mode: effectiveShortcutMode)
        switch action {
        case .start: startRecording()
        case .stop: finishRecording()
        case .cancel: cancelRecording()
        case .none: break
        }
    }

    private func applyPersistedModelConfiguration(
        _ localConfiguration: LocalModelConfiguration,
        for stage: ModelStage,
        resetDraft: Bool
    ) {
        if stage == .asr {
            savedConfiguration.asr = localConfiguration.asr.model
            savedEndpoints.asrBaseURL = localConfiguration.asr.baseURL
            savedASRAPIKey = localConfiguration.asr.apiKey
            hasASRAPIKey = !localConfiguration.asr.apiKey.isEmpty
            if resetDraft {
                draftASR = localConfiguration.asr.model
                draftEndpoints.asrBaseURL = localConfiguration.asr.baseURL
                pendingASRAPIKey = localConfiguration.asr.apiKey
            }
        } else {
            savedConfiguration.rewrite = localConfiguration.rewrite.model
            savedEndpoints.rewriteBaseURL = localConfiguration.rewrite.baseURL
            savedRewriteAPIKey = localConfiguration.rewrite.apiKey
            hasRewriteAPIKey = !localConfiguration.rewrite.apiKey.isEmpty
            if resetDraft {
                draftRewrite = localConfiguration.rewrite.model
                draftEndpoints.rewriteBaseURL = localConfiguration.rewrite.baseURL
                pendingRewriteAPIKey = localConfiguration.rewrite.apiKey
            }
        }
    }

    private func invalidateValidation(_ stage: ModelStage) {
        validationTasks[stage]?.cancel()
        validationTasks[stage] = nil
        validationTokens[stage] = nil
        modelValidationStates[stage] = .idle
    }

    @discardableResult
    private func commitCompletedInput(
        _ result: LastInputResult,
        persistOverride: Bool? = nil
    ) -> Bool {
        guard !result.isEmpty else { return false }
        historyExpiryTask?.cancel()
        let shouldPersist = persistOverride ?? productPreferences.historyEnabled
        if !shouldPersist {
            historyEntries.removeAll { !persistedHistoryIDs.contains($0.id) }
        }
        historyEntries.removeAll { $0.id == result.id }
        historyEntries.insert(result, at: 0)
        historyEntries.sort { $0.timestamp > $1.timestamp }
        lastInput = result
        if InputCompletionNavigationPolicy.destination == .history {
            selectedPage = .history
        }
        historyUsingRaw = productPreferences.writingMode == .verbatim
        isOriginalExpanded = true

        if shouldPersist {
            do {
                try historyStore.append(result)
                persistedHistoryIDs.insert(result.id)
                return true
            } catch {
                persistedHistoryIDs.remove(result.id)
                historyEntries.removeAll { entry in
                    entry.id != result.id && !persistedHistoryIDs.contains(entry.id)
                }
                scheduleRecentHistoryExpiry(for: result.id)
                return false
            }
        }

        scheduleRecentHistoryExpiry(for: result.id)
        return false
    }

    private func scheduleRecentHistoryExpiry(for resultID: UUID) {
        historyExpiryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(300))
            guard let self, !Task.isCancelled else { return }
            guard !self.persistedHistoryIDs.contains(resultID) else { return }
            self.historyEntries.removeAll { $0.id == resultID }
            if self.lastInput?.id == resultID {
                self.lastInput = self.historyEntries.first
                self.historyUsingRaw = false
            }
        }
    }

    private func appendAudioLevel(_ level: Double) {
        audioLevel = level
        waveform.append(level)
        audioLevels = waveform.samples
    }

    private func resetWaveform() {
        waveform.reset()
        audioLevels = []
        audioLevel = 0.03
    }

    private func completeRecording(
        rawText: String,
        preparedText: String? = nil,
        rewriteResult: RewriteResult?,
        didFallback: Bool,
        persistOverride: Bool? = nil,
        isProductionCompletion: Bool = true
    ) {
        asrClient = nil
        processingTask = nil
        let preparedText = preparedText ?? LeadingSpeechFillerSanitizer.sanitize(rawText)
        guard !preparedText.isEmpty else {
            showRecorderError(SpeechPipelineError.emptyASRResult.localizedDescription)
            return
        }
        liveTranscript = preparedText
        let result = SpeechResultFactory.make(
            rawText: rawText,
            preparedText: preparedText,
            rewriteResult: rewriteResult,
            writingMode: productPreferences.writingMode
        )
        guard !result.isEmpty else {
            showRecorderError(SpeechPipelineError.emptyASRResult.localizedDescription)
            return
        }
        let finalText = productPreferences.writingMode == .verbatim
            ? result.rawText
            : result.rewrittenText
        recordDailyCharacterStatistics(
            finalText: finalText,
            isProductionCompletion: isProductionCompletion,
            completedAt: result.timestamp
        )
        let capturedTarget = capturedTextInputTarget
        let currentCapture = textInputClient.captureTarget()
        let currentAvailability: CompletionTextInputTargetAvailability
        let currentTarget: CapturedTextInputTarget?
        switch currentCapture {
        case .target(let target):
            currentAvailability = .editable
            currentTarget = target
        case .secureField:
            currentAvailability = .secure
            currentTarget = nil
        case .unavailable:
            currentAvailability = .unavailable
            currentTarget = nil
        }
        let targetDecision = CompletionTextInputTargetPolicy.decide(
            current: currentAvailability,
            hasCapturedTarget: capturedTarget != nil,
            preferCapturedTarget: qaSimulatedInputConfiguration?.targetBundleIdentifier != nil
        )
        let target: CapturedTextInputTarget?
        switch targetDecision {
        case .current:
            target = currentTarget
        case .captured:
            target = capturedTarget
        case .unavailable:
            target = nil
        }
        capturedTextInputTarget = nil
        let insertionOutcome = textInputClient.insert(finalText, into: target)
        if let rewriteResult, productPreferences.grammarValidationEnabled {
            grammarStatus = rewriteResult.grammarValid
                ? "语法检查通过"
                : "已修正 \(rewriteResult.grammarIssues.count) 处语法问题"
        } else {
            grammarStatus = ""
        }
        let persisted = commitCompletedInput(result, persistOverride: persistOverride)
        diagnosticLog.write(
            .info,
            component: "pipeline",
            event: "input.completed",
            metadata: [
                "used_fallback": String(didFallback),
                "persisted": String(persisted),
                "insertion_outcome": insertionOutcomeLogValue(insertionOutcome),
                "target_choice": targetDecisionLogValue(targetDecision),
                "raw_characters": String(result.rawText.count),
                "final_characters": String(finalText.count),
            ]
        )
        historyUsingRaw = productPreferences.writingMode == .verbatim
        guard insertionOutcome.didWriteIntoTarget else {
            if insertionOutcome.requiresManualPaste {
                showRecorderError("未找到可输入的文本框，结果已复制，请手动粘贴")
            } else {
                showRecorderError("未找到可输入的文本框，结果已保留在历史中")
            }
            return
        }
        recorderState = .idle
        liveTranscript = ""
        recorderStatusMessage = ""
        if productPreferences.historyEnabled && !persisted {
            showFeedback("历史保存失败，本次会话仍可查看")
        }
    }

    private func recordDailyCharacterStatistics(
        finalText: String,
        isProductionCompletion: Bool,
        completedAt: Date
    ) {
        guard let characterCount = DailyCharacterCountingPolicy.characterCount(
            for: finalText,
            isProductionCompletion: isProductionCompletion
        ) else { return }

        let completionDayKey = DailyCharacterDay.key(for: completedAt)
        if completionDayKey != displayedStatisticsDayKey {
            displayedStatisticsDayKey = completionDayKey
            todayGeneratedCharacterCount = 0
        }
        do {
            todayGeneratedCharacterCount = try statisticsStore.record(
                characterCount: characterCount,
                at: completedAt
            )
            diagnosticLog.write(
                .info,
                component: "daily_statistics",
                event: "record.succeeded",
                metadata: [
                    "characters": String(characterCount),
                    "daily_total": String(todayGeneratedCharacterCount),
                ]
            )
        } catch {
            let (updatedTotal, overflowed) = todayGeneratedCharacterCount
                .addingReportingOverflow(characterCount)
            if !overflowed { todayGeneratedCharacterCount = updatedTotal }
            diagnosticLog.write(
                .error,
                component: "daily_statistics",
                event: "record.failed",
                metadata: ["error_category": Self.errorCategory(error)]
            )
        }
    }

    private func showRecorderError(_ message: String) {
        isQASimulatedRecording = false
        capturedTextInputTarget = nil
        _ = shortcutMachine.cancel()
        recorderState = .blocked
        recorderStatusMessage = message
        showFeedback(message)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard self?.recorderState == .blocked else { return }
            self?.recorderState = .idle
            self?.recorderStatusMessage = ""
        }
    }

    private func handleRealtimeASRFailure(_ message: String) {
        guard recorderState == .recording else { return }
        stopTimer()
        recorder.stop()
        resetWaveform()
        asrClient = nil
        capturedTextInputTarget = nil
        liveTranscript = ""
        diagnosticLog.write(
            .error,
            component: "pipeline",
            event: "asr.failed_while_recording",
            metadata: ["error_category": "asr_session"]
        )
        showRecorderError(message)
    }

    private func refreshAccessibilityStateAndShortcut() {
        let authorized = textInputClient.isAccessibilityAuthorized
        let restartAction = accessibilityRestartCoordinator.updateAuthorization(authorized)
        isAccessibilityAuthorized = authorized
        synchronizeAccessibilityRestartState()
        if restartAction == .presentAlert {
            accessibilityRestartAlert = .restartRequired
        }
        guard shortcutConfiguration.isStandaloneFunctionKey else { return }

        if authorized {
            guard !accessibilityRestartState.requiresRestart else {
                hotKey.unregister()
                isShortcutAccessibilityPermissionRequired = false
                shortcutError = ""
                return
            }
            guard isShortcutAccessibilityPermissionRequired else { return }
            do {
                try hotKey.register(shortcutConfiguration)
                isShortcutAccessibilityPermissionRequired = false
                shortcutError = ""
            } catch {
                isShortcutAccessibilityPermissionRequired = true
                shortcutError = error.localizedDescription
            }
        } else {
            hotKey.unregister()
            isShortcutAccessibilityPermissionRequired = true
            shortcutError = GlobalHotKeyError.accessibilityPermissionRequired.localizedDescription
        }
    }

    private func synchronizeAccessibilityRestartState() {
        accessibilityRestartState = accessibilityRestartCoordinator.state
    }

    private func targetDecisionLogValue(_ decision: CompletionTextInputTargetDecision) -> String {
        switch decision {
        case .current: "current"
        case .captured: "captured"
        case .unavailable: "unavailable"
        }
    }

    private func insertionOutcomeLogValue(_ outcome: CrossApplicationTextInsertionOutcome) -> String {
        switch outcome {
        case .inserted: "inserted"
        case .pasted: "pasted"
        case .typed: "typed"
        case .copiedToClipboard: "copied_to_clipboard"
        case .notInserted: "not_inserted"
        }
    }

    private static func errorCategory(_ error: Error) -> String {
        RealtimeASRClient.errorCategory(error)
    }

    private func runQASimulatedShortcutSequence(_ configuration: QASimulatedInputConfiguration) {
        handleShortcut(.pressed)
        guard recorderState == .recording, isQASimulatedRecording else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + configuration.completionDelay) { [weak self] in
            guard let self, self.recorderState == .recording, self.isQASimulatedRecording else { return }
            self.handleShortcut(.released)
            self.handleShortcut(.pressed)
        }
    }

    private func startQASimulatedRecording(_ configuration: QASimulatedInputConfiguration) {
        let targetCapture = if let bundleIdentifier = configuration.targetBundleIdentifier {
            textInputClient.captureTarget(bundleIdentifier: bundleIdentifier)
        } else {
            textInputClient.captureTarget()
        }
        switch targetCapture {
        case .target(let target):
            capturedTextInputTarget = target
        case .secureField:
            showRecorderError("此处不支持语音输入，请切换到普通文本框")
            return
        case .unavailable:
            capturedTextInputTarget = nil
        }

        resetWaveform()
        liveTranscript = LeadingSpeechFillerSanitizer.sanitize(configuration.text)
        grammarStatus = ""
        recorderStatusMessage = ""
        elapsedSeconds = 0
        isQASimulatedRecording = true
        recorderState = .recording
        startTimer()
        startQAWaveformAnimation()
        diagnosticLog.write(
            .info,
            component: "qa_simulation",
            event: "started",
            metadata: [
                "characters": String(configuration.text.count),
                "has_target_bundle": String(configuration.targetBundleIdentifier != nil),
            ]
        )
    }

    private func startWaveformPreview() {
        resetWaveform()
        recorderState = .recording
        liveTranscript = LeadingSpeechFillerSanitizer.sanitize(qaLiveTranscript ?? "")
        elapsedSeconds = 0
        startTimer()
        startQAWaveformAnimation()
    }

    private func startQAWaveformAnimation() {
        let pattern: [Double] = [0.05, 0.09, 0.14, 0.22, 0.36, 0.58, 0.84, 0.48, 0.27, 0.13, 0.07]
        var index = 0
        waveformPreviewTimer?.invalidate()
        waveformPreviewTimer = Timer.scheduledTimer(withTimeInterval: 0.11, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.appendAudioLevel(pattern[index % pattern.count])
            index += 1
        }
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.elapsedSeconds += 1
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func showFeedback(_ message: String) {
        feedbackMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if self?.feedbackMessage == message { self?.feedbackMessage = "" }
        }
    }
}
