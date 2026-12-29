import AppKit
import Combine
import Foundation
import VoiceInputCore

enum AppPage: String, CaseIterable, Identifiable {
    case home
    case statistics
    case dictionary
    case history
    case models
    case input
    case system
    case about

    var id: String { rawValue }
    var isSettingsPage: Bool {
        switch self {
        case .models, .input, .system, .about: true
        case .home, .statistics, .dictionary, .history: false
        }
    }
    var title: String {
        switch self {
        case .home: "主页"
        case .statistics: "统计"
        case .dictionary: "词典"
        case .history: "历史"
        case .models: "模型"
        case .input: "录音与输入"
        case .system: "系统"
        case .about: "关于"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .statistics: "chart.bar"
        case .dictionary: "book.closed"
        case .history: "clock.arrow.circlepath"
        case .models: "cpu"
        case .input: "waveform"
        case .system: "gearshape.2"
        case .about: "info.circle"
        }
    }
}

enum RecorderUIState: Equatable {
    case idle
    case starting
    case recording
    case processing
    case completed
    case cancelled
    case blocked
    case microphoneUnavailable
}

enum FunctionKeyListenerFeedback: Equatable {
    case notApplicable
    case permissionRequired
    case unregistered
    case registered(lastDetectedAt: Date?)
    case unavailable(detail: String)

    var isRegistered: Bool {
        if case .registered = self { return true }
        return false
    }
}

enum AccessibilityRestartAlert: String, Identifiable {
    case restartRequired
    case restartFailed

    var id: String { rawValue }
}

private enum SystemPermissionKind: String {
    case microphone
    case accessibility
}

final class ApplicationModel: ObservableObject, @unchecked Sendable {
    @Published private(set) var currentPage: AppPage = .home
    @Published var settingsPage: SettingsPage = .models
    @Published var isSettingsPresented = false
    @Published var isAddingDictionaryWord = false

    var selectedPage: AppPage? {
        get { currentPage }
        set {
            guard let page = newValue else { return }
            if let settings = SettingsPage(rawValue: page.rawValue) {
                showSettings(settings)
            } else {
                isSettingsPresented = false
                currentPage = page
                if page == .statistics { refreshDailyCharacterStatistics() }
                if page == .history { pruneHistory() }
            }
        }
    }

    func showSettings(_ page: SettingsPage? = nil) {
        guard !isShortcutSheetPresented else { return }
        if let page { settingsPage = page }
        if settingsPage == .system { refreshSetupPermissions() }
        isSettingsPresented = true
    }

    func showHome() {
        if isShortcutSheetPresented { cancelShortcutCapture() }
        isAddingDictionaryWord = false
        isSettingsPresented = false
        currentPage = .home
        refreshDailyCharacterStatistics()
    }

    func closeSettings() {
        guard !isShortcutSheetPresented else { return }
        isSettingsPresented = false
    }

    @Published private(set) var hasCompletedOnboarding: Bool
    @Published private(set) var usesManualPaste: Bool
    @Published private(set) var onboardingSettingsPage: AppPage?
    private var microphoneObservation: AnyCancellable?
    private var recordingUsesManualPaste = false

    var isWelcomePresented: Bool { !hasCompletedOnboarding }

    @Published var draftASR: ASRModel
    @Published var draftRewrite: RewriteModel
    @Published var draftEndpoints: ModelEndpointConfiguration
    @Published var pendingASRAPIKey = ""
    @Published var pendingRewriteAPIKey = ""
    @Published var draftRewritePrompt = RewritePromptConfiguration.defaultText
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
        didSet {
            synchronizeRecordingEscapeMonitor()
            microphoneSettings.isRecordingBusy = recorderState == .starting || recorderState == .recording || recorderState == .processing
        }
    }
    let microphoneSettings: MicrophoneSettingsModel
    @Published private(set) var audioLevel: Double = 0.04
    @Published private(set) var audioLevels: [Double] = []
    @Published private(set) var elapsedSeconds = 0
    @Published private(set) var processingElapsedSeconds = 0.0
    @Published private(set) var hasProcessingElapsed = false
    @Published private(set) var processingFeedback = ProcessingFeedback.finalizingRecognition
    @Published private(set) var liveTranscript = ""
    @Published private(set) var grammarStatus = ""
    @Published private(set) var recorderStatusMessage = ""
    @Published private(set) var isMouseRetryRecording = false
    @Published private var isRecordingShortcutPressed = false

    var canRetryMicrophoneConnection: Bool {
        !hasPreparedForTermination && MicrophoneRecoveryPolicy.canRetry(
            isErrorActive: recorderState == .microphoneUnavailable,
            isShortcutPressed: isRecordingShortcutPressed,
            mode: effectiveShortcutMode
        )
    }

    var microphoneConnectionHint: String {
        effectiveShortcutMode == .hold && isRecordingShortcutPressed
            ? "请先松开快捷键" : "请检查设备连接"
    }
    @Published private(set) var shortcutConfiguration: ShortcutConfiguration
    @Published var shortcutMode: ShortcutMode
    @Published var isShortcutSheetPresented = false
    @Published var feedbackMessage = ""
    @Published var shortcutError = ""
    @Published private(set) var isShortcutAccessibilityPermissionRequired = false
    @Published private(set) var isAccessibilityAuthorized: Bool
    @Published private(set) var accessibilityRestartState: AccessibilityPermissionRestartState
    @Published private(set) var microphonePermissionFeedback = PermissionCheckFeedback.idle
    @Published private(set) var accessibilityPermissionFeedback = PermissionCheckFeedback.idle
    @Published private(set) var functionKeyListenerFeedback = FunctionKeyListenerFeedback.unregistered
    @Published private(set) var functionKeySelfTestState = FunctionKeySelfTestState.idle
    @Published private(set) var functionKeySelfTestRemainingSeconds = 0.0
    @Published var accessibilityRestartAlert: AccessibilityRestartAlert?
    @Published var historyUsingRaw = false
    @Published var isOriginalExpanded = true
    @Published var isUndoConfirmationPresented = false
    @Published private(set) var historyEntries: [LastInputResult] = []
    @Published private(set) var lastInput: LastInputResult?
    @Published private(set) var todayGeneratedCharacterCount = 0
    @Published private(set) var todayStatistics: DailyStatisticsSnapshot?
    @Published private(set) var todayStatisticsNotice: String?
    @Published private(set) var todayModelUsage: DailyModelUsageSnapshot?
    @Published private(set) var todayModelUsageNotice: String?
    @Published private(set) var modelUsageHistory: [ModelUsageDay] = []
    @Published private(set) var historyNotice: String?
    @Published var homeStatisticsExplanationOpen = false

    var isInputBusy: Bool {
        recorderState == .starting || recorderState == .recording || recorderState == .processing
    }

    var homePrimaryActionTitle: String {
        switch recorderState {
        case .starting: "取消准备"
        case .recording: "结束录音"
        case .processing: processingFeedback.title
        default:
            switch setupStatus {
            case .modelMissing: "配置语音识别"
            case .microphoneMissing: "检查麦克风权限"
            case .deviceUnavailable: "选择麦克风"
            case .accessibilityMissing: "检查输入权限"
            case .manualPaste, .ready: "开始录音"
            }
        }
    }

    var homePrimaryActionDisabled: Bool {
        recorderState == .processing || qaRecorderPreviewState != nil || hasPreparedForTermination
    }

    func performHomePrimaryAction() {
        guard !homePrimaryActionDisabled else { return }
        switch recorderState {
        case .starting: cancelRecording()
        case .recording: finishRecording()
        default:
            refreshSetupPermissions()
            if setupStatus.tone == .error { showSetupDestination() }
            else { startRecording() }
        }
    }

    var effectiveShortcutMode: ShortcutMode {
        shortcutConfiguration.effectiveMode(configuredMode: shortcutMode)
    }

    private let localModelStore: LocalModelConfigurationStore
    private let historyStore: LocalInputHistoryStore
    private let statisticsStore: LocalDailyCharacterStatisticsStore
    private let modelUsageStore: LocalDailyModelUsageStore
    private var usagePersistenceFailed = false
    private let connectionValidator: ModelConnectionValidating
    private let preferenceStore: ProductPreferencesStore
    private let onboardingStore: OnboardingPreferencesStore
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
    private var recordingSessionID: UUID?
    private var recordingAudioDeliveryGate: RecordingAudioDeliveryGate?
    private var recordingInputReady = false
    private var recordingTargetReady = false
    private var pendingRecordingLevel: Double?
    @Published private(set) var recorderFeedbackStartedAt: ContinuousClock.Instant?
    private var recorderErrorID: UUID?
    private var recordingPreparationTask: DispatchWorkItem?
    private let recordingPreparationQueue = DispatchQueue(label: "com.panghu.voiceinput.recording-preparation", qos: .userInitiated)
    private var processingTask: Task<Void, Never>?
    private var shortcutMachine = ShortcutStateMachine()
    private var capturedTextInputTarget: CapturedTextInputTarget?
    private var waveform = WaveformBuffer(capacity: 32)
    private var waveformDisplayCadence = WaveformDisplayCadence()
    private var timer: Timer?
    private var processingTimer: Timer?
    private var processingStartedAt: ContinuousClock.Instant?
    private var completionFeedbackTask: Task<Void, Never>?
    private let completionSoundPlayer = CompletionSoundPlayer()
    private var completionSoundGate = CompletionSoundGate()
    private var functionKeySelfTestMachine = FunctionKeySelfTestStateMachine()
    private var functionKeySelfTestTimer: Timer?
    private var functionKeySelfTestSuccessTask: Task<Void, Never>?
    private var waveformPreviewTimer: Timer?
    private var historyExpiryTask: Task<Void, Never>?
    private var validationTasks: [ModelStage: Task<Void, Never>] = [:]
    private var validationTokens: [ModelStage: UUID] = [:]
    private var savedASRAPIKey = ""
    private var savedRewriteAPIKey = ""
    private var persistedHistoryIDs: Set<UUID> = []
    private var displayedStatisticsDayKey = DailyCharacterDay.key(for: Date())
    private var statisticsPersistenceFailed = false
    private var completedStatisticsSessionID: UUID?
    private var hasPreparedForTermination = false
    private var hasRequestedApplicationTermination = false
    private var accessibilityRestartEscapeMonitor: Any?
    private var accessibilityRestartCoordinator: AccessibilityPermissionRestartCoordinator
    private var isQASimulatedRecording = false
    private let isWaveformPreviewMode = ProcessInfo.processInfo.arguments.contains("--waveform-preview")
    private let qaRecorderPreviewState: RecorderUIState? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--waveform-preview"),
              let suiteIndex = arguments.firstIndex(of: "--qa-defaults-suite"),
              arguments.indices.contains(suiteIndex + 1),
              arguments[suiteIndex + 1].hasPrefix("VoiceInputQA."),
              let stateIndex = arguments.firstIndex(of: "--qa-recorder-state"),
              arguments.indices.contains(stateIndex + 1) else { return nil }
        switch arguments[stateIndex + 1] {
        case "starting": return .starting
        case "recording": return .recording
        case "processing": return .processing
        case "completed": return .completed
        case "cancelled": return .cancelled
        case "blocked": return .blocked
        case "microphoneUnavailable": return .microphoneUnavailable
        default: return nil
        }
    }()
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
        modelUsageStore: LocalDailyModelUsageStore = LocalDailyModelUsageStore.forCurrentProcess(),
        connectionValidator: ModelConnectionValidating = ModelConnectionValidator(),
        preferenceStore: ProductPreferencesStore = ProductPreferencesStore.forCurrentProcess(),
        onboardingStore: OnboardingPreferencesStore = OnboardingPreferencesStore.forCurrentProcess(),
        shortcutStore: ShortcutConfigurationStore = ShortcutConfigurationStore.forCurrentProcess(),
        microphoneClient: MicrophonePermissionClient = MicrophonePermissionClient(),
        launchClient: LaunchAtLoginClient = LaunchAtLoginClient(),
        relaunchClient: ApplicationRelaunchClient = ApplicationRelaunchClient(),
        recorder: AudioRecorder = AudioRecorder(),
        hotKey: GlobalHotKeyController = GlobalHotKeyController(),
        recordingEscapeMonitor: RecordingEscapeMonitor = RecordingEscapeMonitor(),
        textInputClient: CrossApplicationTextInputClient = CrossApplicationTextInputClient(),
        diagnosticLog: DiagnosticLog = .shared,
        startsSystemMonitoring: Bool = true
    ) {
        self.localModelStore = localModelStore
        self.historyStore = historyStore
        self.statisticsStore = statisticsStore
        self.modelUsageStore = modelUsageStore
        self.connectionValidator = connectionValidator
        self.preferenceStore = preferenceStore
        self.onboardingStore = onboardingStore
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

        var loadedPreferences = preferenceStore.load()
        var localConfiguration: LocalModelConfiguration
        do {
            localConfiguration = try localModelStore.load()
            if localConfiguration.rewrite.systemPrompt == nil {
                // Keep the legacy value in memory if the migration cannot be written yet.
                localConfiguration.rewrite.systemPrompt = loadedPreferences.rewriteSystemPrompt
                    ?? RewritePromptConfiguration.defaultText
                do {
                    localConfiguration = try localModelStore.migrateLegacySystemPrompt(
                        loadedPreferences.rewriteSystemPrompt
                    )
                } catch {
                    diagnosticLog.write(
                        .warning,
                        component: "configuration",
                        event: "prompt_migration.failed",
                        metadata: ["error_category": Self.errorCategory(error)]
                    )
                }
            }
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
                        metadata: DiagnosticErrorMetadata.make(
                            error: error,
                            category: Self.errorCategory(error),
                            safeMessage: "迁移后的 ASR 地址保存失败"
                        )
                    )
                }
            }
        } catch {
            localConfiguration = .default
            diagnosticLog.write(
                .error,
                component: "configuration",
                event: "load.failed",
                metadata: DiagnosticErrorMetadata.make(
                    error: error,
                    category: Self.errorCategory(error),
                    safeMessage: "模型配置加载失败"
                )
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
        hasCompletedOnboarding = onboardingStore.resolveInitialCompletion(
            hasSavedASR: !localConfiguration.asr.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && localConfiguration.asr.model.supportsLiveInput
                && ModelEndpointConfiguration.isValidBaseURL(localConfiguration.asr.baseURL, for: .asr)
        )
        usesManualPaste = onboardingStore.manualPasteSelected
        onboardingSettingsPage = nil
        loadedPreferences.rewriteSystemPrompt = RewritePromptConfiguration.normalized(
            localConfiguration.rewrite.systemPrompt
        )
        productPreferences = loadedPreferences
        microphoneSettings = MicrophoneSettingsModel(
            selectedUID: loadedPreferences.microphoneDeviceUID,
            selectedName: loadedPreferences.microphoneDeviceName,
            recorder: recorder,
            hasPermission: { microphoneClient.currentState() == .authorized },
            onDiagnostic: { event, metadata in
                diagnosticLog.write(.info, component: "recorder", event: event, metadata: metadata)
            }
        )
        draftRewritePrompt = loadedPreferences.rewriteSystemPrompt ?? RewritePromptConfiguration.defaultText
        let persistedHistory: [LastInputResult]
        do {
            persistedHistory = LegacySyntheticHistoryPolicy.visibleEntries(
                try historyStore.prune(retention: loadedPreferences.historyRetention)
            )
        } catch {
            persistedHistory = []
            historyNotice = "暂时无法读取历史记录，原文件未被替换。"
        }
        historyEntries = persistedHistory
        lastInput = persistedHistory.first
        persistedHistoryIDs = Set(persistedHistory.map(\.id))
        do {
            let snapshot = try statisticsStore.snapshot()
            todayStatistics = snapshot
            todayGeneratedCharacterCount = snapshot.totalCharacters
        } catch {
            todayGeneratedCharacterCount = 0
            todayStatistics = nil
            todayStatisticsNotice = "暂时无法读取统计"
            diagnosticLog.write(
                .error,
                component: "daily_statistics",
                event: "load.failed",
                metadata: DiagnosticErrorMetadata.make(
                    error: error,
                    category: Self.errorCategory(error),
                    safeMessage: "当日字符统计加载失败"
                )
            )
        }
        microphoneState = microphoneClient.currentState()
        do {
            try modelUsageStore.prune()
            let history = try modelUsageStore.history()
            modelUsageHistory = history
            todayModelUsage = history.last?.usage ?? .init()
        }
        catch { todayModelUsageNotice = "暂时无法读取模型用量" }
        launchAtLoginState = launchClient.currentState()
        let initialAccessibilityAuthorization = textInputClient.isAccessibilityAuthorized
        isAccessibilityAuthorized = initialAccessibilityAuthorization
        usesManualPaste = onboardingStore.resolveManualPaste(accessibilityAuthorized: initialAccessibilityAuthorization)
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
                "app_version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
                "app_build": Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown",
                "asr_model": localConfiguration.asr.model.rawValue,
                "rewrite_model": localConfiguration.rewrite.model.rawValue,
                "asr_configured": String(!localConfiguration.asr.apiKey.isEmpty),
                "rewrite_configured": String(!localConfiguration.rewrite.apiKey.isEmpty),
            ]
        )

        // Offscreen rendering injects isolated stores and skips global input listeners.
        guard startsSystemMonitoring else { return }
        microphoneObservation = microphoneSettings.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        microphoneSettings.beginMonitoring()
        microphoneSettings.onSelectionChanged = { [weak self] uid, name in
            guard let self else { return }
            self.productPreferences.microphoneDeviceUID = uid
            self.productPreferences.microphoneDeviceName = name
            self.preferenceStore.save(self.productPreferences)
        }
        hotKey.onEvent = { [weak self] event in
            DispatchQueue.main.async { self?.handleShortcut(event) }
        }
        hotKey.onFunctionKeyAvailabilityChanged = { [weak self] error in
            DispatchQueue.main.async {
                guard let self, self.shortcutConfiguration.isStandaloneFunctionKey else { return }
                if let error {
                    self.cancelFunctionKeySelfTest(reason: "listener_unavailable")
                    self.isShortcutAccessibilityPermissionRequired = !GlobalHotKeyController.isAccessibilityAuthorized
                    self.functionKeyListenerFeedback = self.isShortcutAccessibilityPermissionRequired
                        ? .permissionRequired : .unregistered
                    self.shortcutError = error.localizedDescription
                } else {
                    self.isShortcutAccessibilityPermissionRequired = false
                    self.functionKeyListenerFeedback = .registered(lastDetectedAt: nil)
                    self.shortcutError = ""
                }
            }
        }
        recordingEscapeMonitor.onEscape = { [weak self] in
            DispatchQueue.main.async { self?.handleEscape() }
        }
        accessibilityRestartEscapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, self?.accessibilityRestartAlert != nil else { return event }
            self?.deferAccessibilityRestart()
            return nil
        }
        _ = registerShortcut(shortcutConfiguration, trigger: .startup)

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
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(statisticsCalendarDidChange),
                name: name,
                object: nil
            )
        }
        if let qaSimulatedInputConfiguration, qaRecorderPreviewState == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.runQASimulatedShortcutSequence(qaSimulatedInputConfiguration)
            }
        } else if isWaveformPreviewMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.startWaveformPreview()
            }
        }
        if isQACompletionMode, qaRecorderPreviewState == nil,
           historyStore.fileURL != LocalInputHistoryStore.productionFileURL {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self else { return }
                self.commitCompletedInput(.qaCompletion, persistOverride: self.shouldPersistQACompletion)
                self.showFeedback("QA 最终输入已写入历史")
            }
        } else if isQACompletionMode, qaRecorderPreviewState == nil {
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
        microphoneSettings.endMonitoring()
        microphoneObservation = nil
        recordingSessionID = nil
        recordingAudioDeliveryGate?.cancel()
        recordingAudioDeliveryGate = nil
        recordingPreparationTask?.cancel()
        recordingPreparationTask = nil
        timer?.invalidate()
        timer = nil
        processingTimer?.invalidate()
        processingTimer = nil
        processingStartedAt = nil
        completionFeedbackTask?.cancel()
        completionFeedbackTask = nil
        functionKeySelfTestTimer?.invalidate()
        functionKeySelfTestTimer = nil
        functionKeySelfTestSuccessTask?.cancel()
        functionKeySelfTestSuccessTask = nil
        functionKeySelfTestMachine.cancel()
        functionKeySelfTestState = .idle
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
        hotKey.onFunctionKeyAvailabilityChanged = nil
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
        refreshSystemStates(trigger: .appActive)
        refreshDailyCharacterStatistics()
    }

    @objc private func applicationWillTerminate() {
        prepareForTermination()
    }

    func refreshSystemStates(trigger: FunctionKeyRegistrationTrigger = .appActive) {
        let previousMicrophoneState = microphoneState
        diagnosticLog.write(
            .info,
            component: "permission",
            event: "check.requested",
            metadata: [
                "permission": "microphone",
                "previous_state": previousMicrophoneState.rawValue,
                "source": trigger.rawValue,
            ]
        )
        microphoneState = microphoneClient.currentState()
        if microphoneState != previousMicrophoneState {
            microphonePermissionFeedback = microphoneState == .authorized
                ? .succeeded(checkedAt: Date(), detail: "麦克风可用")
                : .denied(checkedAt: Date(), detail: "麦克风未授权")
        }
        logPermissionResult(
            permission: "microphone",
            previousState: previousMicrophoneState.rawValue,
            currentState: microphoneState.rawValue,
            source: trigger.rawValue
        )
        launchAtLoginState = launchClient.currentState()
        let previousAccessibilityState = isAccessibilityAuthorized
        diagnosticLog.write(
            .info,
            component: "permission",
            event: "check.requested",
            metadata: [
                "permission": "accessibility",
                "previous_state": String(previousAccessibilityState),
                "source": trigger.rawValue,
            ]
        )
        refreshAccessibilityStateAndShortcut(trigger: trigger, forceRegistration: true)
        usesManualPaste = onboardingStore.resolveManualPaste(accessibilityAuthorized: isAccessibilityAuthorized)
        if isAccessibilityAuthorized != previousAccessibilityState
            || accessibilityPermissionFeedback != .idle {
            finishAccessibilityPermissionCheck(
                source: trigger.rawValue,
                previousState: previousAccessibilityState
            )
        } else {
            logPermissionResult(
                permission: "accessibility",
                previousState: String(previousAccessibilityState),
                currentState: String(isAccessibilityAuthorized),
                source: trigger.rawValue,
                listenerState: hotKey.registrationState.rawValue
            )
        }
        if !isWaveformPreviewMode,
           !MicrophoneGate.canStartRecording(microphoneState),
           (recorderState == .starting || recorderState == .recording) {
            cancelRecording()
        }
    }

    func refreshDailyCharacterStatistics(now: Date = Date()) {
        let currentDayKey = DailyCharacterDay.key(for: now)
        let didChangeDay = currentDayKey != displayedStatisticsDayKey
        displayedStatisticsDayKey = currentDayKey
        if didChangeDay {
            pruneHistory(now: now)
            todayStatistics = nil
            todayGeneratedCharacterCount = 0
            statisticsPersistenceFailed = false
            usagePersistenceFailed = false
        }
        refreshModelUsage(now: now)
        // Keep unsaved session totals instead of replacing them with an older disk value.
        guard !statisticsPersistenceFailed else { return }
        do {
            let snapshot = try statisticsStore.snapshot(for: now)
            todayStatistics = snapshot
            todayGeneratedCharacterCount = snapshot.totalCharacters
            todayStatisticsNotice = nil
        } catch {
            todayStatisticsNotice = todayStatistics == nil ? "暂时无法读取统计" : "暂时无法刷新，显示上次统计"
            diagnosticLog.write(
                .error,
                component: "daily_statistics",
                event: "load.failed",
                metadata: DiagnosticErrorMetadata.make(
                    error: error,
                    category: Self.errorCategory(error),
                    safeMessage: "当日字符统计刷新失败"
                )
            )
        }
    }

    @objc private func statisticsCalendarDidChange() {
        DispatchQueue.main.async { [weak self] in self?.refreshDailyCharacterStatistics() }
    }

    private func refreshModelUsage(now: Date = Date()) {
        guard !usagePersistenceFailed else { return }
        do {
            try modelUsageStore.prune(through: now)
            modelUsageHistory = try modelUsageStore.history(through: now)
            todayModelUsage = modelUsageHistory.last?.usage ?? .init()
            todayModelUsageNotice = nil
        } catch {
            todayModelUsage = nil
            modelUsageHistory = []
            todayModelUsageNotice = "暂时无法读取模型用量"
        }
    }

    private func recordModelUsage(stage: ModelUsageStage, modelID: String,
                                  tokens: LLMTokenUsage? = nil, audioSeconds: Double? = nil) {
        let receivedAt = Date()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.refreshDailyCharacterStatistics()
            do {
                try self.modelUsageStore.record(stage: stage, modelID: modelID, tokens: tokens,
                                               audioSeconds: audioSeconds, at: receivedAt)
                self.refreshModelUsage()
            } catch {
                self.usagePersistenceFailed = true
                self.todayModelUsage = nil
                self.todayModelUsageNotice = "部分用量未能保存，今日统计不完整"
            }
        }
    }

    func saveModelConfiguration(_ stage: ModelStage) {
        modelConfigurationErrors.removeValue(forKey: stage)
        guard stage == .asr ? draftASR.isValid : draftRewrite.isValid else {
            modelConfigurationErrors[stage] = LocalModelConfigurationError.invalidModelID(stage).localizedDescription
            return
        }
        if stage == .rewrite && draftRewritePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            modelConfigurationErrors[stage] = "系统提示词不能为空，可以重置为默认。"
            return
        }
        let rawBaseURL = (stage == .asr ? draftEndpoints.asrBaseURL : draftEndpoints.rewriteBaseURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = (stage == .asr ? pendingASRAPIKey : pendingRewriteAPIKey)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var normalizedBaseURL = rawBaseURL
        if stage == .asr {
            guard draftASR.supportsLiveInput else {
                modelConfigurationErrors[stage] = LocalModelConfigurationError.unsupportedASRModel.localizedDescription
                return
            }
            guard ModelEndpointConfiguration.isValidBaseURL(rawBaseURL, for: .asr) else {
                modelConfigurationErrors[stage] = ModelValidationRequestError.invalidASRURL.localizedDescription
                showFeedback("请检查 ASR 连接配置")
                return
            }
            do {
                normalizedBaseURL = try ModelValidationRequestBuilder.normalizedASRBaseURL(
                    baseURL: rawBaseURL,
                    model: draftASR
                )
            } catch {
                modelConfigurationErrors[stage] = error.localizedDescription
                showFeedback("请检查 ASR 连接配置")
                return
            }
        } else if !ModelEndpointConfiguration.isValidBaseURL(rawBaseURL, for: .rewrite) {
            modelConfigurationErrors[stage] = ModelValidationRequestError.invalidRewriteURL.localizedDescription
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
                _ = try localModelStore.migrateLegacySystemPrompt(productPreferences.rewriteSystemPrompt)
                persistedConfiguration = try localModelStore.save(asr: ASRModelConnectionConfiguration(
                    model: draftASR,
                    baseURL: normalizedBaseURL,
                    apiKey: apiKey
                ))
            } else {
                persistedConfiguration = try localModelStore.save(rewrite: RewriteModelConnectionConfiguration(
                    model: draftRewrite,
                    baseURL: normalizedBaseURL,
                    apiKey: apiKey,
                    systemPrompt: draftRewritePrompt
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
            modelConfigurationErrors[stage] = "保存失败，请检查配置文件是否可写。"
            showFeedback("保存失败：\(error.localizedDescription)")
            diagnosticLog.write(
                .error,
                component: "configuration",
                event: "stage_save.failed",
                metadata: DiagnosticErrorMetadata.make(
                    error: error,
                    category: Self.errorCategory(error),
                    safeMessage: "模型阶段配置保存失败"
                ).merging([
                    "stage": stage.rawValue,
                ]) { current, _ in current }
            )
        }
    }

    func isModelConfigurationDirty(_ stage: ModelStage) -> Bool {
        if stage == .asr {
            return draftASR != savedConfiguration.asr
                || draftEndpoints.asrBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) != savedEndpoints.asrBaseURL
                || pendingASRAPIKey.trimmingCharacters(in: .whitespacesAndNewlines) != savedASRAPIKey
        }
        return draftRewritePrompt != (productPreferences.rewriteSystemPrompt ?? RewritePromptConfiguration.defaultText)
            || draftRewrite != savedConfiguration.rewrite
            || draftEndpoints.rewriteBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) != savedEndpoints.rewriteBaseURL
            || pendingRewriteAPIKey.trimmingCharacters(in: .whitespacesAndNewlines) != savedRewriteAPIKey
    }

    var isModelConfigurationComplete: Bool {
        hasASRAPIKey && hasRewriteAPIKey
            && savedConfiguration.asr.supportsLiveInput && savedConfiguration.rewrite.isValid
            && ModelEndpointConfiguration.isValidBaseURL(savedEndpoints.asrBaseURL, for: .asr)
            && ModelEndpointConfiguration.isValidBaseURL(savedEndpoints.rewriteBaseURL, for: .rewrite)
    }

    var isASRConfigurationReady: Bool {
        !savedASRAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && savedConfiguration.asr.supportsLiveInput
            && ModelEndpointConfiguration.isValidBaseURL(savedEndpoints.asrBaseURL, for: .asr)
    }

    private var setupReadiness: SetupReadiness {
        SetupReadiness(
            hasSavedASR: isASRConfigurationReady,
            microphoneAuthorized: microphoneState == .authorized,
            deviceAvailable: !microphoneSettings.hasLoadedDevices
                || (microphoneSettings.currentDevice != nil && microphoneSettings.deviceError == nil),
            accessibilityAuthorized: isAccessibilityAuthorized,
            manualPasteSelected: usesManualPaste,
            isCheckingPermissions: microphonePermissionFeedback.isChecking || accessibilityPermissionFeedback.isChecking,
            isBusy: isInputBusy || hasPreparedForTermination
        )
    }

    var setupStatus: SetupReadinessStatus { setupReadiness.status }
    var configurationIssues: [SetupReadinessStatus] {
        var readiness = setupReadiness
        readiness.deviceAvailable = microphoneSettings.hasLoadedDevices
            && microphoneSettings.currentDevice != nil && microphoneSettings.deviceError == nil
        return readiness.configurationIssues(hasCompleteModels: isModelConfigurationComplete)
    }
    var configurationStatusTitle: String {
        guard let issue = configurationIssues.first else { return "配置完整" }
        if issue == .microphoneMissing && microphoneState == .unknown { return "请检查麦克风权限" }
        return issue.title
    }
    var configurationStatusDetail: String {
        configurationIssues.isEmpty ? "已保存模型、麦克风及自动输入权限全部就绪。云端连接请使用验证连接检查。"
            : configurationIssues.map(\.title).joined(separator: "；")
    }
    var configurationDestination: AppPage {
        switch configurationIssues.first ?? .ready {
        case .modelMissing, .ready: .models
        case .microphoneMissing, .accessibilityMissing, .manualPaste: .system
        case .deviceUnavailable: .input
        }
    }
    var setupStatusTitle: String {
        setupStatus == .microphoneMissing && microphoneState == .unknown ? "麦克风待检查" : setupStatus.title
    }
    var setupStatusDetail: String {
        let issues = setupReadiness.issues
        if !issues.isEmpty { return issues.map(\.title).joined(separator: "；") + "。点击处理当前问题。" }
        if setupStatus == .manualPaste { return "你已选择手动粘贴，结果会复制到剪贴板。辅助功能尚未授权。" }
        return "本机权限和已保存配置齐全，不代表云端连接已验证。"
    }
    var canCompleteOnboarding: Bool { setupReadiness.canCompleteAutomatically }
    var canCompleteOnboardingManually: Bool { setupReadiness.canCompleteManually }

    func showOnboardingSettings(_ page: AppPage = .models) {
        guard !isInputBusy, !hasPreparedForTermination else { return }
        if hasCompletedOnboarding { showSettings(SettingsPage(rawValue: page.rawValue) ?? .models) }
        else { onboardingSettingsPage = page }
        if page == .system { refreshSetupPermissions() }
    }

    func returnToWelcome() {
        guard !hasCompletedOnboarding, !isInputBusy else { return }
        refreshSetupPermissions()
        onboardingSettingsPage = nil
    }

    func refreshSetupPermissions() {
        guard !hasPreparedForTermination else { return }
        refreshSystemStates()
        microphoneSettings.beginMonitoring()
    }

    func completeOnboarding(manualPaste: Bool) {
        guard !hasCompletedOnboarding, !microphonePermissionFeedback.isChecking,
              !accessibilityPermissionFeedback.isChecking else { return }
        // Re-read at the action boundary; stale permission badges cannot complete setup.
        refreshSetupPermissions()
        guard manualPaste ? canCompleteOnboardingManually : canCompleteOnboarding else { return }
        onboardingStore.complete(manualPaste: manualPaste)
        usesManualPaste = manualPaste
        hasCompletedOnboarding = true
        onboardingSettingsPage = nil
        selectedPage = .home
    }

    func setManualPasteEnabled(_ enabled: Bool) {
        guard !isInputBusy, !hasPreparedForTermination else { return }
        let selected = enabled && !isAccessibilityAuthorized
        usesManualPaste = selected
        onboardingStore.setManualPaste(selected)
    }

    func showSetupDestination() {
        guard !isInputBusy, !hasPreparedForTermination else { return }
        let page: AppPage = switch setupStatus {
        case .modelMissing, .ready: .models
        case .microphoneMissing, .accessibilityMissing, .manualPaste: .system
        case .deviceUnavailable: .input
        }
        if hasCompletedOnboarding { selectedPage = page }
        else { showOnboardingSettings(page) }
    }

    func removeCredential(_ stage: ModelStage) {
        do {
            _ = try localModelStore.migrateLegacySystemPrompt(productPreferences.rewriteSystemPrompt)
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

    var canImportModelConfiguration: Bool {
        !isInputBusy && !hasPreparedForTermination
    }

    func readModelConfigurationImport(from url: URL) throws -> LocalModelConfiguration {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try localModelStore.decodeImport(data: Data(contentsOf: url))
    }

    @discardableResult
    func importModelConfiguration(_ configuration: LocalModelConfiguration) -> Bool {
        guard canImportModelConfiguration else {
            showFeedback("请等待当前输入结束后再导入")
            return false
        }
        do {
            let persisted = try localModelStore.importConfiguration(configuration)
            for stage in [ModelStage.asr, .rewrite] {
                applyPersistedModelConfiguration(persisted, for: stage, resetDraft: true)
                modelConfigurationErrors.removeValue(forKey: stage)
                invalidateValidation(stage)
            }
            showFeedback("模型配置和系统提示词已导入，下一次输入生效")
            return true
        } catch {
            showFeedback(Self.configurationTransferError(error, action: "导入"))
            return false
        }
    }

    func exportModelConfiguration(to url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            // Retry a previously blocked migration before exporting the saved configuration.
            _ = try localModelStore.migrateLegacySystemPrompt(productPreferences.rewriteSystemPrompt)
            try localModelStore.exportConfiguration(to: url)
            showFeedback("已导出保存的模型配置和系统提示词")
        } catch {
            showFeedback(Self.configurationTransferError(error, action: "导出"))
        }
    }

    func savedModelConfigurationJSON() throws -> String {
        guard FileManager.default.fileExists(atPath: localModelStore.fileURL.path) else { throw CocoaError(.fileReadNoSuchFile) }
        _ = try localModelStore.migrateLegacySystemPrompt(productPreferences.rewriteSystemPrompt)
        return try localModelStore.savedConfigurationJSON()
    }

    func exportModelConfigurationJSON(_ json: String, to url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try localModelStore.exportJSON(json, to: url)
    }

    private static func configurationTransferError(_ error: Error, action: String) -> String {
        if let configurationError = error as? LocalModelConfigurationError {
            return "\(action)失败：\(configurationError.localizedDescription)"
        }
        return "\(action)失败，请检查文件格式和读写权限。"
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
        let modelID = (stage == .asr ? draftASR.rawValue : draftRewrite.rawValue)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let asrProtocol = draftASR.protocolKind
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
                    apiKey: apiKey,
                    asrProtocol: asrProtocol,
                    onUsage: { [weak self] usage in
                        self?.recordModelUsage(stage: .llm, modelID: modelID, tokens: usage)
                    }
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
                    metadata: DiagnosticErrorMetadata.make(
                        error: error,
                        category: Self.errorCategory(error),
                        safeMessage: "模型连接验证失败"
                    ).merging([
                        "stage": stage.rawValue,
                        "model": modelID,
                    ]) { current, _ in current }
                )
            }
        }
    }

    func selectWritingMode(_ mode: WritingMode) {
        guard !isInputBusy else { return }
        productPreferences.writingMode = mode
        preferenceStore.save(productPreferences)
        showFeedback("已切换到\(mode.displayName)")
    }

    func setHistoryRetention(_ retention: HistoryRetention) {
        productPreferences.historyRetention = retention
        preferenceStore.save(productPreferences)
        pruneHistory()
    }

    func pruneHistory(now: Date = Date()) {
        do {
            let retained = try historyStore.prune(retention: productPreferences.historyRetention, now: now)
            persistedHistoryIDs = Set(retained.map(\.id))
            let cutoff = productPreferences.historyRetention.cutoff(at: now)
            historyEntries.removeAll { $0.timestamp < cutoff }
            if let lastInput, !historyEntries.contains(where: { $0.id == lastInput.id }) {
                self.lastInput = historyEntries.first
            }
            historyNotice = nil
        } catch {
            historyNotice = "历史清理失败，请检查本地存储。原文件未被替换。"
        }
    }

    func copyHistoryEntry(_ entry: LastInputResult, raw: Bool = false) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(raw ? entry.rawText : entry.rewrittenText, forType: .string)
        showFeedback("已复制")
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

    func setAppearance(_ appearance: AppAppearance) {
        productPreferences.appearance = appearance
        preferenceStore.save(productPreferences)
    }

    func setCompletionSoundEnabled(_ enabled: Bool) {
        productPreferences.completionSoundEnabled = enabled
        preferenceStore.save(productPreferences)
        if !enabled { completionSoundGate.cancel() }
    }

    func previewCompletionSound() {
        if !completionSoundPlayer.play() { showFeedback("提示音暂时无法播放") }
    }

    func recorderFeedbackDidAppear(_ state: RecorderUIState) {
        guard qaRecorderPreviewState == nil,
              recorderState == state,
              state == .completed || state == .cancelled else { return }
        // The model owns the deadline; appearing late must never restart it.
        if state == .completed, completionSoundGate.consume() {
            _ = completionSoundPlayer.play()
        }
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

    func copyRecentInputResult(useRaw: Bool = false) {
        guard let lastInput else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(useRaw ? lastInput.rawText : lastInput.rewrittenText, forType: .string)
        showFeedback(useRaw ? "已复制原始转写" : "已复制最终文字")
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
        guard qaRecorderPreviewState == nil else { return }
        switch MicrophoneGate.action(for: microphoneState) {
        case .requestPermission:
            let previousState = microphoneState.rawValue
            beginPermissionCheck(.microphone, previousState: previousState, source: "user")
            microphoneClient.requestAccess { [weak self] state in
                guard let self else { return }
                self.microphoneState = state
                self.finishMicrophonePermissionCheck(
                    state,
                    source: "permission_response",
                    previousState: previousState
                )
            }
        case .openSystemSettings:
            microphonePermissionFeedback = .denied(
                checkedAt: Date(),
                detail: "系统未授权，已打开麦克风设置"
            )
            logPermissionResult(
                permission: "microphone",
                previousState: microphoneState.rawValue,
                currentState: microphoneState.rawValue,
                source: "user"
            )
            microphoneClient.openSystemSettings()
        case .startRecording:
            startRecording()
        }
    }

    func performMicrophonePermissionAction() {
        switch MicrophoneGate.action(for: microphoneState) {
        case .requestPermission, .openSystemSettings:
            performMicrophoneAction()
        case .startRecording:
            checkMicrophonePermission()
        }
    }

    func checkMicrophonePermission() {
        guard !microphonePermissionFeedback.isChecking else { return }
        let previousState = microphoneState.rawValue
        beginPermissionCheck(.microphone, previousState: previousState, source: "user")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            let currentState = self.microphoneClient.currentState()
            self.microphoneState = currentState
            self.finishMicrophonePermissionCheck(currentState, source: "user", previousState: previousState)
        }
    }

    func startRecording() {
        beginRecording(isMouseRetry: false)
    }

    func retryMicrophoneConnection() {
        guard qaRecorderPreviewState == nil,
              canRetryMicrophoneConnection, shortcutMachine.beginRecording() else { return }
        beginRecording(isMouseRetry: true)
    }

    private func beginRecording(isMouseRetry: Bool) {
        guard qaRecorderPreviewState == nil,
              recorderState != .starting, recorderState != .recording, recorderState != .processing,
              !hasPreparedForTermination else { return }
        guard hasCompletedOnboarding || qaSimulatedInputConfiguration != nil else {
            _ = shortcutMachine.cancel()
            showFeedback("请先完成欢迎页中的设置")
            return
        }
        _ = shortcutMachine.beginRecording()
        recordingUsesManualPaste = usesManualPaste
        recorderErrorID = nil
        isMouseRetryRecording = isMouseRetry
        resetProcessingFeedback()
        capturedTextInputTarget = nil
        let sessionID = UUID()
        recordingSessionID = sessionID
        recordingAudioDeliveryGate?.cancel()
        recordingAudioDeliveryGate = nil
        recordingInputReady = false
        recordingTargetReady = false
        pendingRecordingLevel = nil

        if let qaSimulatedInputConfiguration {
            startQASimulatedRecording(qaSimulatedInputConfiguration)
            return
        }
        // Publish feedback before AX, file I/O or audio hardware preparation.
        resetWaveform()
        liveTranscript = ""
        grammarStatus = ""
        recorderStatusMessage = ""
        elapsedSeconds = 0
        recorderState = .starting
        diagnosticLog.write(.info, component: "recorder", event: "recording.requested",
                            metadata: ["session_id": sessionID.uuidString])
        let targetPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let previousMicrophoneState = microphoneState
        microphoneState = microphoneClient.currentState()
        logPermissionResult(
            permission: "microphone",
            previousState: previousMicrophoneState.rawValue,
            currentState: microphoneState.rawValue,
            source: "recording_gate"
        )
        guard MicrophoneGate.canStartRecording(microphoneState) else {
            showRecorderError("请先完成麦克风授权")
            return
        }

        // Saved configuration is already in memory; unsaved edits do not affect this session.
        let configuration = ASRModelConnectionConfiguration(
            model: savedConfiguration.asr, baseURL: savedEndpoints.asrBaseURL, apiKey: savedASRAPIKey
        )
        guard isASRConfigurationReady else {
            showRecorderError("请先在设置中配置 ASR 模型和 API Key")
            return
        }

        // Resolve the key-down target in parallel with hardware/network startup.
        // Audio stays local until this check permits delivery.
        let manualPaste = recordingUsesManualPaste
        let preparation = DispatchWorkItem { [weak self, textInputClient] in
            let target: TextInputTargetCapture = manualPaste
                ? .unavailable : targetPID.map { textInputClient.captureTarget(processIdentifier: $0) } ?? .unavailable
            DispatchQueue.main.async { [weak self] in
                guard let self, self.recordingSessionID == sessionID,
                      self.recorderState == .starting else { return }
                self.recordingPreparationTask = nil
                switch target {
                case .target(let target): self.capturedTextInputTarget = target
                case .secureField:
                    self.showRecorderError("此处不支持语音输入，请切换到普通文本框")
                    return
                case .unavailable: self.capturedTextInputTarget = nil
                }
                self.recordingTargetReady = true
                self.diagnosticLog.write(.info, component: "recorder", event: "recording.target_ready",
                                         metadata: ["session_id": sessionID.uuidString])
                self.recordingAudioDeliveryGate?.allowDelivery()
                self.publishRecordingReadyIfPrepared(sessionID: sessionID)
            }
        }
        recordingPreparationTask = preparation
        recordingPreparationQueue.async(execute: preparation)
        startAudioSession(configuration: configuration, sessionID: sessionID)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.recordingSessionID == sessionID,
                  self.recorderState == .starting, !self.recordingTargetReady else { return }
            self.showRecorderError("输入位置暂未就绪，请重新尝试")
        }
    }

    private func publishRecordingReadyIfPrepared(sessionID: UUID) {
        guard recordingSessionID == sessionID, recorderState == .starting,
              recordingInputReady, recordingTargetReady else { return }
        recorderState = .recording
        if let pendingRecordingLevel { appendAudioLevel(pendingRecordingLevel) }
        self.pendingRecordingLevel = nil
        startTimer()
        diagnosticLog.write(.info, component: "recorder", event: "recording.started",
                            metadata: ["mode": productPreferences.writingMode.rawValue,
                                       "session_id": sessionID.uuidString, "ready_basis": "first_pcm_and_target"])
    }

    private func startAudioSession(configuration: ASRModelConnectionConfiguration, sessionID: UUID) {
        processingTask?.cancel()
        let client = RealtimeASRClient(diagnosticLog: diagnosticLog)
        client.onUsage = { [weak self] seconds in
            self?.recordModelUsage(stage: .asr, modelID: configuration.model.rawValue, audioSeconds: seconds)
        }
        client.onTranscript = { [weak self] text in
            guard let self, self.recordingSessionID == sessionID,
                  self.recorderState == .recording else { return }
            self.liveTranscript = text
        }
        client.onFailure = { [weak self] message in
            guard self?.recordingSessionID == sessionID else { return }
            self?.handleRealtimeASRFailure(message)
        }
        asrClient = client
        let deliveryGate = RecordingAudioDeliveryGate(onData: { [weak client] in client?.append($0) }) { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.recordingSessionID == sessionID else { return }
                self.showRecorderError("输入位置检查超时，请重新尝试")
            }
        }
        recordingAudioDeliveryGate = deliveryGate
        do {
            // Enqueue device startup before synchronous network-client setup.
            // PCM stays in deliveryGate until the main-queue target check permits it.
            recorder.start(
                selectedDeviceUID: productPreferences.microphoneDeviceUID,
                waveformSensitivity: productPreferences.waveformSensitivity,
                onLevel: { [weak self] level in
                    guard let self, self.recordingSessionID == sessionID else { return }
                    if self.recorderState == .recording { self.appendAudioLevel(level) }
                    else if self.recorderState == .starting { self.pendingRecordingLevel = level }
                },
                onPCMData: { [weak deliveryGate] data in deliveryGate?.append(data) },
                onFailure: { [weak self] error in
                    guard let self, self.recordingSessionID == sessionID,
                          self.recorderState == .starting || self.recorderState == .recording
                            || self.recorderState == .processing else { return }
                    self.handleRecordingFailure(error, isMicrophoneFailure: true, duringRecording: true)
                }
            ) { [weak self] result in
                guard let self, self.recordingSessionID == sessionID,
                      self.recorderState == .starting else { return }
                switch result {
                case .success:
                    self.recordingInputReady = true
                    self.publishRecordingReadyIfPrepared(sessionID: sessionID)
                case .failure(let error):
                    self.handleRecordingFailure(error, isMicrophoneFailure: true)
                }
            }
            try client.start(configuration: configuration)
        } catch {
            handleRecordingFailure(error, isMicrophoneFailure: false)
        }
    }

    private func handleRecordingFailure(_ error: Error, isMicrophoneFailure: Bool,
                                        duringRecording: Bool = false) {
        stopTimer()
        recorder.stop()
        asrClient?.cancel()
        asrClient = nil
        resetWaveform()
        liveTranscript = ""
        diagnosticLog.write(
            .error,
            component: "recorder",
            event: duringRecording ? "recording.input_failed" : "recording.start_failed",
            metadata: DiagnosticErrorMetadata.make(
                error: error,
                category: Self.errorCategory(error),
                safeMessage: isMicrophoneFailure
                    ? (duringRecording ? "录音设备输入中断" : "录音设备启动失败")
                    : "语音识别会话启动失败"
            )
        )
        showRecorderError(error.localizedDescription, microphoneConnectionFailure: isMicrophoneFailure)
    }

    func finishRecording() {
        guard qaRecorderPreviewState == nil else { return }
        if recorderState == .starting {
            cancelRecording()
            return
        }
        guard recorderState == .recording else { return }
        _ = shortcutMachine.cancel()
        stopTimer()
        resetWaveform()
        beginProcessingFeedback()
        diagnosticLog.write(.info, component: "recorder", event: "recording.finish_requested")
        let sessionID = recordingSessionID
        recorder.stop { [weak self] in
            guard let self, self.recordingSessionID == sessionID,
                  self.recorderState == .processing else { return }
            self.finishStoppedRecording()
        }
    }

    private func finishStoppedRecording() {
        let sessionID = recordingSessionID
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
            DispatchQueue.main.asyncAfter(deadline: .now() + qaSimulatedInputConfiguration.processingDelay) { [weak self] in
                guard let self, self.recordingSessionID == sessionID,
                      self.recorderState == .processing else { return }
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
        // stop has drained the converted 16 kHz, mono, signed 16-bit PCM stream.
        let pcmByteCount = recordingAudioDeliveryGate?.deliveredPCMByteCount ?? 0
        let audioDurationSeconds: Double? = pcmByteCount > 0 && pcmByteCount < Int.max
            ? Double(pcmByteCount) / 32_000 : nil
        let preferences = productPreferences
        var localConfiguration = try? localModelStore.load()
        if localConfiguration?.rewrite.systemPrompt == nil {
            // Preserve the legacy prompt when its first migration was blocked by a write error.
            localConfiguration?.rewrite.systemPrompt = preferences.rewriteSystemPrompt
                ?? RewritePromptConfiguration.defaultText
        }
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
                let asrFinalizationMilliseconds = self.currentProcessingDurationMilliseconds()
                self.diagnosticLog.write(
                    .info,
                    component: "pipeline",
                    event: "asr.finalization_succeeded",
                    metadata: ["duration_ms": String(asrFinalizationMilliseconds)]
                )
                var rewriteResult: RewriteResult?
                var didFallback = false
                if preferences.writingMode == .rewrite {
                    if let rewriteConfiguration = localConfiguration?.rewrite,
                       !rewriteConfiguration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        do {
                            DispatchQueue.main.async { [weak self] in
                                guard self?.recordingSessionID == sessionID,
                                      self?.recorderState == .processing else { return }
                                self?.processingFeedback = .rewriting
                                self?.recorderStatusMessage = ProcessingFeedback.rewriting.title
                            }
                            rewriteResult = try await self.rewriteClient.process(
                                configuration: rewriteConfiguration,
                                rawText: preparedText,
                                preferences: preferences,
                                onUsage: { [weak self] usage in
                                    self?.recordModelUsage(stage: .llm, modelID: rewriteConfiguration.model.rawValue, tokens: usage)
                                }
                            )
                        } catch {
                            didFallback = true
                            self.diagnosticLog.write(
                                .warning,
                                component: "pipeline",
                                event: "rewrite.fallback_to_raw",
                                metadata: DiagnosticErrorMetadata.make(
                                    error: error,
                                    category: Self.errorCategory(error),
                                    safeMessage: "轻量改写失败，已回退原声转写"
                                )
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
                    guard let self, self.recordingSessionID == sessionID,
                          self.recorderState == .processing else { return }
                    self.completeRecording(
                        rawText: rawText,
                        preparedText: preparedText,
                        rewriteResult: rewriteResult,
                        didFallback: didFallback,
                        audioDurationSeconds: audioDurationSeconds
                    )
                }
            } catch is CancellationError {
                return
            } catch {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.recordingSessionID == sessionID,
                          self.recorderState == .processing else { return }
                    self.diagnosticLog.write(
                        .error,
                        component: "pipeline",
                        event: "asr.failed",
                        metadata: DiagnosticErrorMetadata.make(
                            error: error,
                            category: Self.errorCategory(error),
                            safeMessage: "语音识别处理失败"
                        )
                    )
                    self.showRecorderError(RealtimeASRClient.userFacingMessage(for: error))
                }
            }
        }
    }

    func cancelRecording() {
        guard qaRecorderPreviewState == nil else { return }
        guard recorderState == .starting || recorderState == .recording
            || recorderState == .processing else { return }
        recorderErrorID = nil
        isMouseRetryRecording = false
        recordingSessionID = nil
        recordingAudioDeliveryGate?.cancel()
        recordingAudioDeliveryGate = nil
        recordingPreparationTask?.cancel()
        recordingPreparationTask = nil
        stopTimer()
        resetProcessingFeedback()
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
        recorderFeedbackStartedAt = .now
        recorderState = .cancelled
        scheduleFeedbackDismissal(for: .cancelled)
    }

    func saveShortcut(_ configuration: ShortcutConfiguration) {
        let previous = shortcutConfiguration
        cancelFunctionKeySelfTest(reason: "shortcut_changed")
        guard registerShortcut(configuration, trigger: .shortcutChanged) else {
            let failedError = shortcutError
            let failedPermissionState = isShortcutAccessibilityPermissionRequired
            let failedListenerFeedback = functionKeyListenerFeedback
            _ = registerShortcut(previous, trigger: .shortcutChanged)
            shortcutError = failedError
            isShortcutAccessibilityPermissionRequired = failedPermissionState
            functionKeyListenerFeedback = failedListenerFeedback
            return
        }
        shortcutConfiguration = configuration
        shortcutStore.save(configuration: configuration)
        if configuration.isStandaloneFunctionKey {
            shortcutMode = .toggle
            shortcutStore.save(mode: .toggle)
        }
        isShortcutSheetPresented = false
        showFeedback("快捷键已保存，下次输入生效")
    }

    func beginShortcutCapture() {
        guard !isShortcutSheetPresented else { return }
        cancelFunctionKeySelfTest(reason: "shortcut_capture")
        hotKey.unregister()
        functionKeyListenerFeedback = shortcutConfiguration.isStandaloneFunctionKey ? .unregistered : .notApplicable
        shortcutError = ""
        isShortcutAccessibilityPermissionRequired = false
        isShortcutSheetPresented = true
    }

    func cancelShortcutCapture() {
        isShortcutSheetPresented = false
        _ = registerShortcut(shortcutConfiguration, trigger: .shortcutChanged)
    }

    func requestShortcutAccessibilityPermission() {
        guard !accessibilityPermissionFeedback.isChecking else { return }
        beginPermissionCheck(
            .accessibility,
            previousState: String(isAccessibilityAuthorized),
            source: "user"
        )
        let authorized = textInputClient.requestAccessibilityPermission()
        if authorized {
            refreshAccessibilityStateAndShortcut(trigger: .permissionResponse, forceRegistration: true)
            finishAccessibilityPermissionCheck(source: "permission_response")
        } else {
            isAccessibilityAuthorized = textInputClient.isAccessibilityAuthorized
            isShortcutAccessibilityPermissionRequired = true
            shortcutError = "请在系统设置的“隐私与安全性 → 辅助功能”中允许声流，然后返回重新检查"
            functionKeyListenerFeedback = .permissionRequired
            accessibilityPermissionFeedback = .denied(
                checkedAt: Date(),
                detail: "系统未授权，已打开辅助功能设置"
            )
            logPermissionResult(
                permission: "accessibility",
                previousState: "false",
                currentState: String(isAccessibilityAuthorized),
                source: "permission_response",
                listenerState: hotKey.registrationState.rawValue
            )
            textInputClient.openAccessibilitySettings()
        }
    }

    var microphonePermissionDetail: String {
        permissionFeedbackDetail(microphonePermissionFeedback, fallback: microphoneState.title)
    }

    var accessibilityPermissionDetail: String {
        let fallback: String
        if !isAccessibilityAuthorized {
            fallback = "需要辅助功能权限"
        } else {
            fallback = switch accessibilityRestartState {
        case .notRequired: "可监听 Fn 并写入其他应用"
        case .promptRequired, .pending: "已授权，等待重启"
        case .restarting: "已授权，正在重启"
        case .failed: "已授权，重启失败"
            }
        }
        return permissionFeedbackDetail(accessibilityPermissionFeedback, fallback: fallback)
    }

    var accessibilityPermissionActionTitle: String {
        if accessibilityPermissionFeedback.isChecking { return "检查中…" }
        guard isAccessibilityAuthorized else { return "授权辅助功能" }
        return switch accessibilityRestartState {
        case .notRequired: "重新检查"
        case .promptRequired, .pending: "立即重启"
        case .restarting: "正在重启"
        case .failed: "重试重启"
        }
    }

    var isAccessibilityPermissionActionDisabled: Bool {
        accessibilityRestartState == .restarting || accessibilityPermissionFeedback.isChecking
    }

    var microphonePermissionActionTitle: String {
        if microphonePermissionFeedback.isChecking { return "检查中…" }
        if microphoneState == .authorized { return "重新检查" }
        return microphoneState == .notDetermined ? "授权麦克风" : "打开系统设置"
    }

    var isMicrophonePermissionActionDisabled: Bool {
        microphonePermissionFeedback.isChecking
    }

    var functionKeyListenerDetail: String {
        switch functionKeyListenerFeedback {
        case .notApplicable: "当前使用组合键，不需要 Fn 监听"
        case .permissionRequired: "未注册 · 需要辅助功能权限"
        case .unregistered:
            accessibilityRestartState.requiresRestart ? "未注册 · 重启后生效" : "Fn 监听未注册"
        case .registered(let lastDetectedAt):
            if let lastDetectedAt {
                "Fn 监听已注册 · 最近识别 \(Self.timeText(lastDetectedAt))"
            } else {
                "Fn 监听已注册"
            }
        case .unavailable(let detail): "Fn 监听不可用 · \(detail)"
        }
    }

    var functionKeySelfTestButtonTitle: String {
        if case .waiting = functionKeySelfTestState { return "取消测试" }
        return "测试 Fn"
    }

    var isFunctionKeySelfTestRunning: Bool {
        if case .waiting = functionKeySelfTestState { return true }
        return false
    }

    var functionKeySelfTestDetail: String? {
        switch functionKeySelfTestState {
        case .idle: nil
        case .waiting:
            "请在 \(String(format: "%.1f", functionKeySelfTestRemainingSeconds)) 秒内按一次物理 Fn；本次不会开始录音"
        case .succeeded(let detectedAt):
            "Fn 已识别 · \(Self.timeText(detectedAt))；本次没有触发录音"
        case .timedOut:
            "未检测到 Fn。请重新检查辅助功能、确认快捷键仍为 Fn，或重新打开声流后再试"
        }
    }

    var isFunctionKeySelfTestActionDisabled: Bool {
        !isFunctionKeySelfTestRunning
            && (!isAccessibilityAuthorized || accessibilityRestartState.requiresRestart)
    }

    var shouldShowShortcutRestartNotice: Bool {
        accessibilityRestartCoordinator.shouldShowShortcutRestartNotice(
            isStandaloneFunctionKey: shortcutConfiguration.isStandaloneFunctionKey
        )
    }

    var shortcutRestartNoticeMessage: String {
        accessibilityRestartState == .failed
            ? "重启失败，声流仍在运行。"
            : "重启后启用 Fn"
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
            checkAccessibilityPermission()
        }
    }

    func checkAccessibilityPermission() {
        guard !accessibilityPermissionFeedback.isChecking else { return }
        let previousState = isAccessibilityAuthorized
        beginPermissionCheck(
            .accessibility,
            previousState: String(previousState),
            source: "user"
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.refreshAccessibilityStateAndShortcut(trigger: .userPermissionCheck, forceRegistration: true)
            self.finishAccessibilityPermissionCheck(
                source: "user",
                previousState: previousState
            )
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
                    metadata: DiagnosticErrorMetadata.make(
                        error: error,
                        category: Self.errorCategory(error),
                        safeMessage: "应用重启失败"
                    )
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
        if NSApp.isActive, selectedPage == .home, homeStatisticsExplanationOpen {
            homeStatisticsExplanationOpen = false
            return
        }
        if isShortcutSheetPresented {
            cancelShortcutCapture()
        } else if NSApp.isActive, isSettingsPresented {
            closeSettings()
        } else if qaRecorderPreviewState != nil {
            liveTranscript = ""
            recorderStatusMessage = ""
            recorderState = .idle
        } else if recorderState == .microphoneUnavailable {
            recorderErrorID = nil
            recorderStatusMessage = ""
            _ = shortcutMachine.cancel()
            recorderState = .idle
        } else if recorderState == .starting || recorderState == .recording || recorderState == .processing {
            cancelRecording()
        }
    }

    private func synchronizeRecordingEscapeMonitor() {
        let isRecording = recorderState == .starting || recorderState == .recording
            || recorderState == .processing || recorderState == .microphoneUnavailable
        let shouldMonitor = isRecording || (qaRecorderPreviewState != nil && recorderState != .idle)
        let isGlobalMonitorAvailable = recordingEscapeMonitor.setRecordingActive(shouldMonitor)
        if shouldMonitor, !isGlobalMonitorAvailable {
            diagnosticLog.write(
                .warning,
                component: "recorder",
                event: "escape_global_monitor.unavailable"
            )
        }
    }

    private func handleShortcut(_ event: ShortcutEvent) {
        guard qaRecorderPreviewState == nil else { return }
        let wasPressed = isRecordingShortcutPressed
        isRecordingShortcutPressed = event == .pressed
        // A held key from the failed attempt must be released before a new attempt.
        if recorderState == .microphoneUnavailable, event == .pressed, wasPressed { return }
        diagnosticLog.write(
            .info,
            component: "hotkey",
            event: "event_received",
            metadata: [
                "shortcut_kind": shortcutConfiguration.isStandaloneFunctionKey ? "function_key" : "combination",
                "event_state": event == .pressed ? "pressed" : "released",
                "registration_state": hotKey.registrationState.rawValue,
            ]
        )
        if shortcutConfiguration.isStandaloneFunctionKey {
            let now = Date()
            let selfTestResolution = functionKeySelfTestMachine.handle(event, now: now)
            functionKeySelfTestState = functionKeySelfTestMachine.state
            switch selfTestResolution {
            case .succeeded:
                completeFunctionKeySelfTest(at: now)
                return
            case .consumed:
                diagnosticLog.write(.debug, component: "hotkey", event: "self_test.release_consumed")
                return
            case .notConsumed:
                if event == .pressed {
                    functionKeyListenerFeedback = .registered(lastDetectedAt: now)
                }
            }
        }
        // Ignored recording presses must not arm a new shortcut session while processing.
        guard recorderState != .processing else { return }
        let action = shortcutMachine.handle(event, mode: effectiveShortcutMode)
        diagnosticLog.write(
            .info,
            component: "hotkey",
            event: "action_resolved",
            metadata: ["action": shortcutActionLogValue(action)]
        )
        switch action {
        case .start: startRecording()
        case .stop: finishRecording()
        case .cancel: cancelRecording()
        case .none: break
        }
    }

    func startFunctionKeySelfTest() {
        guard shortcutConfiguration.isStandaloneFunctionKey else { return }
        guard isAccessibilityAuthorized else {
            functionKeyListenerFeedback = .permissionRequired
            shortcutError = GlobalHotKeyError.accessibilityPermissionRequired.localizedDescription
            diagnosticLog.write(
                .warning,
                component: "hotkey",
                event: "self_test.blocked",
                metadata: ["reason": "accessibility_permission_required"]
            )
            return
        }
        if !functionKeyListenerFeedback.isRegistered {
            refreshAccessibilityStateAndShortcut(trigger: .userPermissionCheck, forceRegistration: true)
        }
        guard functionKeyListenerFeedback.isRegistered else {
            diagnosticLog.write(
                .warning,
                component: "hotkey",
                event: "self_test.blocked",
                metadata: ["reason": "listener_unavailable"]
            )
            return
        }

        cancelFunctionKeySelfTest(reason: "restart")
        let now = Date()
        functionKeySelfTestMachine.start(now: now, timeout: 5)
        functionKeySelfTestState = functionKeySelfTestMachine.state
        functionKeySelfTestRemainingSeconds = 5
        diagnosticLog.write(.info, component: "hotkey", event: "self_test.started")
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.updateFunctionKeySelfTest()
        }
        functionKeySelfTestTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func cancelFunctionKeySelfTest() {
        cancelFunctionKeySelfTest(reason: "user")
    }

    private func updateFunctionKeySelfTest() {
        let now = Date()
        if functionKeySelfTestMachine.advance(now: now) {
            functionKeySelfTestTimer?.invalidate()
            functionKeySelfTestTimer = nil
            functionKeySelfTestRemainingSeconds = 0
            functionKeySelfTestState = functionKeySelfTestMachine.state
            diagnosticLog.write(.warning, component: "hotkey", event: "self_test.timed_out")
            return
        }
        functionKeySelfTestRemainingSeconds = functionKeySelfTestMachine.remainingSeconds(at: now)
    }

    private func completeFunctionKeySelfTest(at date: Date) {
        functionKeySelfTestTimer?.invalidate()
        functionKeySelfTestTimer = nil
        functionKeySelfTestRemainingSeconds = 0
        functionKeySelfTestState = functionKeySelfTestMachine.state
        functionKeyListenerFeedback = .registered(lastDetectedAt: date)
        diagnosticLog.write(
            .info,
            component: "hotkey",
            event: "self_test.succeeded",
            metadata: ["registration_state": hotKey.registrationState.rawValue]
        )
        functionKeySelfTestSuccessTask?.cancel()
        functionKeySelfTestSuccessTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, case .succeeded = self.functionKeySelfTestState else { return }
            self.functionKeySelfTestMachine.cancel()
            self.functionKeySelfTestState = .idle
            self.functionKeySelfTestSuccessTask = nil
        }
    }

    private func cancelFunctionKeySelfTest(reason: String) {
        guard functionKeySelfTestState != .idle else { return }
        functionKeySelfTestTimer?.invalidate()
        functionKeySelfTestTimer = nil
        functionKeySelfTestSuccessTask?.cancel()
        functionKeySelfTestSuccessTask = nil
        functionKeySelfTestRemainingSeconds = 0
        functionKeySelfTestMachine.cancel()
        functionKeySelfTestState = .idle
        diagnosticLog.write(
            .info,
            component: "hotkey",
            event: "self_test.cancelled",
            metadata: ["reason": reason]
        )
    }

    private func shortcutActionLogValue(_ action: ShortcutAction) -> String {
        switch action {
        case .start: "start"
        case .stop: "stop"
        case .cancel: "cancel"
        case .none: "none"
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
            productPreferences.rewriteSystemPrompt = RewritePromptConfiguration.normalized(
                localConfiguration.rewrite.systemPrompt
            )
            if resetDraft {
                draftRewritePrompt = localConfiguration.rewrite.systemPrompt
                    ?? RewritePromptConfiguration.defaultText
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
                pruneHistory()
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
        // The current-level indicator must respond even while history is between buckets.
        audioLevel = level
        guard let displayedLevel = waveformDisplayCadence.sample(
            level, at: ProcessInfo.processInfo.systemUptime
        ) else { return }
        waveform.append(displayedLevel)
        audioLevels = waveform.samples
    }

    private func resetWaveform() {
        waveform.reset()
        waveformDisplayCadence.reset()
        audioLevels = []
        audioLevel = 0.03
    }

    private func completeRecording(
        rawText: String,
        preparedText: String? = nil,
        rewriteResult: RewriteResult?,
        didFallback: Bool,
        persistOverride: Bool? = nil,
        isProductionCompletion: Bool = true,
        audioDurationSeconds: Double? = nil
    ) {
        guard recorderState == .processing else { return }
        let sessionID = recordingSessionID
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
        let capturedTarget = capturedTextInputTarget
        let currentCapture: TextInputTargetCapture = recordingUsesManualPaste ? .unavailable : textInputClient.captureTarget()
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
        // Never wait for the success animation: write first, then publish feedback.
        let insertionOutcome: CrossApplicationTextInsertionOutcome
        if recordingUsesManualPaste {
            // Manual delivery never activates another app or posts a paste event.
            NSPasteboard.general.clearContents()
            insertionOutcome = NSPasteboard.general.setString(finalText, forType: .string) ? .copiedToClipboard : .notInserted
        } else {
            insertionOutcome = textInputClient.insert(finalText, into: target, isStillValid: { [weak self] in
                self?.recordingSessionID == sessionID && self?.recorderState == .processing
            })
        }
        // Target activation pumps the run loop; cancellation can arrive inside insert.
        guard recordingSessionID == sessionID, recorderState == .processing else { return }
        recordDailyCharacterStatistics(
            finalText: finalText,
            isProductionCompletion: isProductionCompletion,
            audioDurationSeconds: audioDurationSeconds,
            completedAt: Date()
        )
        let processingDurationMilliseconds = finishProcessingMeasurement()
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
                "processing_duration_ms": String(processingDurationMilliseconds),
                "raw_characters": String(result.rawText.count),
                "final_characters": String(finalText.count),
            ]
        )
        historyUsingRaw = productPreferences.writingMode == .verbatim
        if recordingUsesManualPaste && insertionOutcome == .copiedToClipboard {
            processingFeedback = .manualPaste
            recorderStatusMessage = processingFeedback.title
            recorderFeedbackStartedAt = .now
            recorderState = .completed
            scheduleFeedbackDismissal(for: .completed)
            if productPreferences.historyEnabled && !persisted {
                showFeedback("历史保存失败，本次会话仍可查看")
            }
            return
        }
        guard insertionOutcome.didWriteIntoTarget else {
            if insertionOutcome.requiresManualPaste {
                showRecorderError("未找到可输入的文本框，结果已复制，请手动粘贴")
            } else {
                showRecorderError("未找到可输入的文本框，结果已保留在历史中")
            }
            return
        }
        processingFeedback = if didFallback {
            .completedWithOriginal
        } else if productPreferences.writingMode == .verbatim {
            .completedVerbatim
        } else {
            .completedRewrite
        }
        recorderStatusMessage = processingFeedback.title
        completionSoundGate.prepare(outcome: insertionOutcome, enabled: productPreferences.completionSoundEnabled)
        recorderFeedbackStartedAt = .now
        recorderState = .completed
        scheduleFeedbackDismissal(for: .completed)
        if productPreferences.historyEnabled && !persisted {
            showFeedback("历史保存失败，本次会话仍可查看")
        }
    }

    private func recordDailyCharacterStatistics(
        finalText: String,
        isProductionCompletion: Bool,
        audioDurationSeconds: Double?,
        completedAt: Date
    ) {
        guard let characterCount = DailyCharacterCountingPolicy.characterCount(
            for: finalText,
            isProductionCompletion: isProductionCompletion
        ), let sessionID = recordingSessionID,
           completedStatisticsSessionID != sessionID else { return }
        completedStatisticsSessionID = sessionID

        let completionDayKey = DailyCharacterDay.key(for: completedAt)
        if completionDayKey != displayedStatisticsDayKey {
            refreshDailyCharacterStatistics(now: completedAt)
        }
        let sessionSnapshot: DailyStatisticsSnapshot?
        do {
            sessionSnapshot = try todayStatistics?.adding(
                characterCount: characterCount,
                audioDurationSeconds: audioDurationSeconds
            )
        } catch {
            todayStatisticsNotice = "统计超出支持范围，本次未计入"
            return
        }
        if statisticsPersistenceFailed {
            todayStatistics = sessionSnapshot
            todayGeneratedCharacterCount = sessionSnapshot?.totalCharacters ?? 0
            return
        }
        do {
            let snapshot = try statisticsStore.record(
                characterCount: characterCount,
                audioDurationSeconds: audioDurationSeconds,
                at: completedAt
            )
            todayStatistics = snapshot
            todayGeneratedCharacterCount = snapshot.totalCharacters
            todayStatisticsNotice = nil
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
            statisticsPersistenceFailed = true
            todayStatistics = sessionSnapshot
            todayGeneratedCharacterCount = sessionSnapshot?.totalCharacters ?? 0
            todayStatisticsNotice = sessionSnapshot == nil
                ? "暂时无法读取和保存统计" : "统计未保存，重启后可能缺失"
            diagnosticLog.write(
                .error,
                component: "daily_statistics",
                event: "record.failed",
                metadata: DiagnosticErrorMetadata.make(
                    error: error,
                    category: Self.errorCategory(error),
                    safeMessage: "当日字符统计保存失败"
                )
            )
        }
    }

    private func showRecorderError(_ message: String, microphoneConnectionFailure: Bool = false) {
        let errorID = UUID()
        recorderErrorID = errorID
        recordingSessionID = nil
        recordingAudioDeliveryGate?.cancel()
        recordingAudioDeliveryGate = nil
        recordingPreparationTask?.cancel()
        recordingPreparationTask = nil
        stopTimer()
        recorder.stop()
        processingTask?.cancel()
        processingTask = nil
        asrClient?.cancel()
        asrClient = nil
        resetWaveform()
        liveTranscript = ""
        recorderFeedbackStartedAt = nil
        if processingStartedAt != nil {
            _ = finishProcessingMeasurement()
        }
        completionFeedbackTask?.cancel()
        completionFeedbackTask = nil
        isQASimulatedRecording = false
        isMouseRetryRecording = false
        capturedTextInputTarget = nil
        _ = shortcutMachine.cancel()
        recorderStatusMessage = microphoneConnectionFailure ? "请检查设备连接" : message
        recorderState = microphoneConnectionFailure ? .microphoneUnavailable : .blocked
        guard !microphoneConnectionFailure else { return }
        showFeedback(message)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard self?.recorderState == .blocked, self?.recorderErrorID == errorID else { return }
            self?.recorderErrorID = nil
            self?.recorderState = .idle
            self?.recorderStatusMessage = ""
            self?.resetProcessingFeedback()
        }
    }

    private func handleRealtimeASRFailure(_ message: String) {
        guard recorderState == .starting || recorderState == .recording else { return }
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
            metadata: DiagnosticErrorMetadata.make(
                category: "asr_session",
                safeMessage: "录音期间 ASR 会话失败"
            )
        )
        showRecorderError(message)
    }

    private func refreshAccessibilityStateAndShortcut(
        trigger: FunctionKeyRegistrationTrigger,
        forceRegistration: Bool
    ) {
        let authorized = textInputClient.isAccessibilityAuthorized
        let restartAction = accessibilityRestartCoordinator.updateAuthorization(authorized)
        isAccessibilityAuthorized = authorized
        synchronizeAccessibilityRestartState()
        if restartAction == .presentAlert {
            accessibilityRestartAlert = .restartRequired
        }
        guard shortcutConfiguration.isStandaloneFunctionKey else {
            functionKeyListenerFeedback = .notApplicable
            return
        }

        if authorized {
            guard !accessibilityRestartState.requiresRestart else {
                cancelFunctionKeySelfTest(reason: "restart_required")
                hotKey.unregister()
                isShortcutAccessibilityPermissionRequired = false
                shortcutError = ""
                functionKeyListenerFeedback = .unregistered
                return
            }
            if !forceRegistration, hotKey.registrationState == .functionKey {
                if case .registered(let lastDetectedAt) = functionKeyListenerFeedback {
                    functionKeyListenerFeedback = .registered(lastDetectedAt: lastDetectedAt)
                } else {
                    functionKeyListenerFeedback = .registered(lastDetectedAt: nil)
                }
                return
            }
            let action = FunctionKeyRegistrationPolicy.action(
                isStandaloneFunctionKey: true,
                isAccessibilityAuthorized: true,
                isBusy: recorderState == .starting || recorderState == .recording || recorderState == .processing,
                trigger: trigger
            )
            if action == .deferred {
                diagnosticLog.write(
                    .info,
                    component: "hotkey",
                    event: "registration.deferred",
                    metadata: ["trigger": trigger.rawValue, "reason": "recording_or_processing"]
                )
                return
            }
            _ = registerShortcut(shortcutConfiguration, trigger: trigger)
        } else {
            cancelFunctionKeySelfTest(reason: "permission_unavailable")
            hotKey.unregister()
            isShortcutAccessibilityPermissionRequired = true
            shortcutError = GlobalHotKeyError.accessibilityPermissionRequired.localizedDescription
            functionKeyListenerFeedback = .permissionRequired
        }
    }

    @discardableResult
    private func registerShortcut(
        _ configuration: ShortcutConfiguration,
        trigger: FunctionKeyRegistrationTrigger
    ) -> Bool {
        diagnosticLog.write(
            .info,
            component: "hotkey",
            event: "registration.requested",
            metadata: [
                "trigger": trigger.rawValue,
                "shortcut_kind": configuration.isStandaloneFunctionKey ? "function_key" : "combination",
                "previous_state": hotKey.registrationState.rawValue,
            ]
        )
        do {
            try hotKey.register(configuration)
            shortcutError = ""
            isShortcutAccessibilityPermissionRequired = false
            functionKeyListenerFeedback = configuration.isStandaloneFunctionKey
                ? .registered(lastDetectedAt: nil)
                : .notApplicable
            diagnosticLog.write(
                .info,
                component: "hotkey",
                event: "registration.succeeded",
                metadata: [
                    "trigger": trigger.rawValue,
                    "registration_state": hotKey.registrationState.rawValue,
                ]
            )
            return true
        } catch {
            let needsPermission = error is GlobalHotKeyError && !GlobalHotKeyController.isAccessibilityAuthorized
            isShortcutAccessibilityPermissionRequired = needsPermission
            shortcutError = error.localizedDescription
            if configuration.isStandaloneFunctionKey {
                functionKeyListenerFeedback = needsPermission
                    ? .permissionRequired
                    : .unavailable(detail: error.localizedDescription)
            } else {
                functionKeyListenerFeedback = .notApplicable
            }
            var metadata = DiagnosticErrorMetadata.make(
                error: error,
                category: Self.errorCategory(error),
                safeMessage: "快捷键监听注册失败"
            )
            metadata["trigger"] = trigger.rawValue
            metadata["registration_state"] = hotKey.registrationState.rawValue
            diagnosticLog.write(
                .error,
                component: "hotkey",
                event: "registration.failed",
                metadata: metadata
            )
            return false
        }
    }

    private func beginPermissionCheck(
        _ permission: SystemPermissionKind,
        previousState: String,
        source: String
    ) {
        let feedback = PermissionCheckFeedback.checking(startedAt: Date())
        switch permission {
        case .microphone: microphonePermissionFeedback = feedback
        case .accessibility: accessibilityPermissionFeedback = feedback
        }
        diagnosticLog.write(
            .info,
            component: "permission",
            event: "check.requested",
            metadata: [
                "permission": permission.rawValue,
                "previous_state": previousState,
                "source": source,
            ]
        )
    }

    private func finishMicrophonePermissionCheck(
        _ state: MicrophonePermissionState,
        source: String,
        previousState: String? = nil
    ) {
        let now = Date()
        microphonePermissionFeedback = state == .authorized
            ? .succeeded(checkedAt: now, detail: "麦克风可用")
            : .denied(checkedAt: now, detail: "麦克风未授权")
        logPermissionResult(
            permission: "microphone",
            previousState: previousState ?? microphoneState.rawValue,
            currentState: state.rawValue,
            source: source
        )
    }

    private func finishAccessibilityPermissionCheck(
        source: String,
        previousState: Bool? = nil
    ) {
        usesManualPaste = onboardingStore.resolveManualPaste(accessibilityAuthorized: isAccessibilityAuthorized)
        let now = Date()
        if !isAccessibilityAuthorized {
            accessibilityPermissionFeedback = .denied(checkedAt: now, detail: "系统未授权")
        } else if shortcutConfiguration.isStandaloneFunctionKey,
                  !accessibilityRestartState.requiresRestart,
                  !functionKeyListenerFeedback.isRegistered {
            accessibilityPermissionFeedback = .failed(
                checkedAt: now,
                detail: "系统已授权，但 Fn 监听注册失败"
            )
        } else {
            let detail: String
            if shortcutConfiguration.isStandaloneFunctionKey {
                detail = accessibilityRestartState.requiresRestart
                    ? "系统已授权，重启后注册 Fn 监听"
                    : "系统已授权，Fn 监听已注册"
            } else {
                detail = "系统已授权"
            }
            accessibilityPermissionFeedback = .succeeded(checkedAt: now, detail: detail)
        }
        logPermissionResult(
            permission: "accessibility",
            previousState: String(previousState ?? isAccessibilityAuthorized),
            currentState: String(isAccessibilityAuthorized),
            source: source,
            listenerState: hotKey.registrationState.rawValue
        )
    }

    private func logPermissionResult(
        permission: String,
        previousState: String,
        currentState: String,
        source: String,
        listenerState: String? = nil
    ) {
        var metadata = [
            "permission": permission,
            "previous_state": previousState,
            "current_state": currentState,
            "source": source,
        ]
        if let listenerState { metadata["listener_state"] = listenerState }
        diagnosticLog.write(
            .info,
            component: "permission",
            event: "check.result",
            metadata: metadata
        )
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

    private func permissionFeedbackDetail(
        _ feedback: PermissionCheckFeedback,
        fallback: String
    ) -> String {
        switch feedback {
        case .idle: fallback
        case .checking: "检查中…"
        case .succeeded(let checkedAt, let detail),
             .denied(let checkedAt, let detail),
             .failed(let checkedAt, let detail):
            "\(detail) · \(Self.timeText(checkedAt))"
        }
    }

    private static func timeText(_ date: Date) -> String {
        DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .medium)
    }

    private func runQASimulatedShortcutSequence(_ configuration: QASimulatedInputConfiguration) {
        handleShortcut(.pressed)
        guard recorderState == .recording, isQASimulatedRecording else { return }
        let sessionID = recordingSessionID
        DispatchQueue.main.asyncAfter(deadline: .now() + configuration.completionDelay) { [weak self] in
            guard let self, self.recordingSessionID == sessionID,
                  self.recorderState == .recording, self.isQASimulatedRecording else { return }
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
        if let qaRecorderPreviewState {
            // Display-only fixture: no recording, pipeline completion, insertion or timers.
            liveTranscript = LeadingSpeechFillerSanitizer.sanitize(qaLiveTranscript ?? "")
            elapsedSeconds = 12
            processingElapsedSeconds = 1.2
            hasProcessingElapsed = qaRecorderPreviewState == .processing || qaRecorderPreviewState == .completed
            processingFeedback = qaRecorderPreviewState == .completed ? .completedVerbatim : .finalizingRecognition
            recorderStatusMessage = qaRecorderPreviewState == .blocked ? "语音服务暂时不可用，请稍后重试" : ""
            if qaRecorderPreviewState == .recording {
                // Static fixtures already contain display-spaced samples.
                [0.05, 0.14, 0.36, 0.84, 0.48, 0.27, 0.07].forEach { waveform.append($0) }
                audioLevels = waveform.samples
                audioLevel = audioLevels.last ?? 0.03
            }
            recorderState = qaRecorderPreviewState
            return
        }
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

    private func beginProcessingFeedback() {
        processingTimer?.invalidate()
        completionFeedbackTask?.cancel()
        completionFeedbackTask = nil
        processingStartedAt = .now
        processingElapsedSeconds = 0
        hasProcessingElapsed = true
        processingFeedback = .finalizingRecognition
        recorderStatusMessage = processingFeedback.title
        recorderState = .processing
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.updateProcessingElapsedSeconds()
        }
        processingTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func updateProcessingElapsedSeconds() {
        guard let processingStartedAt else { return }
        processingElapsedSeconds = Self.seconds(processingStartedAt.duration(to: .now))
    }

    private func currentProcessingDurationMilliseconds() -> Int64 {
        guard let processingStartedAt else {
            return Int64((processingElapsedSeconds * 1_000).rounded())
        }
        return Self.milliseconds(processingStartedAt.duration(to: .now))
    }

    @discardableResult
    private func finishProcessingMeasurement() -> Int64 {
        updateProcessingElapsedSeconds()
        processingTimer?.invalidate()
        processingTimer = nil
        let milliseconds = currentProcessingDurationMilliseconds()
        processingStartedAt = nil
        return milliseconds
    }

    private func resetProcessingFeedback() {
        recorderFeedbackStartedAt = nil
        completionSoundGate.cancel()
        processingTimer?.invalidate()
        processingTimer = nil
        processingStartedAt = nil
        completionFeedbackTask?.cancel()
        completionFeedbackTask = nil
        processingElapsedSeconds = 0
        hasProcessingElapsed = false
        processingFeedback = .finalizingRecognition
    }

    private func scheduleFeedbackDismissal(for state: RecorderUIState) {
        guard let startedAt = recorderFeedbackStartedAt else { return }
        completionFeedbackTask?.cancel()
        completionFeedbackTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(until: startedAt.advanced(by: RecorderFeedbackTiming.totalDuration), clock: .continuous)
            } catch {
                return
            }
            guard let self, self.recorderState == state,
                  self.recorderFeedbackStartedAt == startedAt else { return }
            // Preserve the expired frame until the next session resets the retained capsule.
            self.completionSoundGate.cancel()
            self.recorderState = .idle
            self.liveTranscript = ""
            self.recorderStatusMessage = ""
            self.processingElapsedSeconds = 0
            self.hasProcessingElapsed = false
            self.processingFeedback = .finalizingRecognition
            self.completionFeedbackTask = nil
        }
    }

    private static func seconds(_ duration: Duration) -> Double {
        let components = duration.components
        return Double(components.seconds) + Double(components.attoseconds) / 1_000_000_000_000_000_000
    }

    private static func milliseconds(_ duration: Duration) -> Int64 {
        let components = duration.components
        return components.seconds * 1_000
            + Int64(components.attoseconds / 1_000_000_000_000_000)
    }

    private func showFeedback(_ message: String) {
        feedbackMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if self?.feedbackMessage == message { self?.feedbackMessage = "" }
        }
    }
}
