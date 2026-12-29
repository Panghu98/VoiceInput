import Foundation
import VoiceInputCore

struct TestHarness {
    private(set) var passed = 0
    private(set) var failed = 0

    mutating func check(_ condition: @autoclosure () -> Bool, _ name: String) {
        if condition() {
            passed += 1
            print("✓ \(name)")
        } else {
            failed += 1
            print("✗ \(name)")
        }
    }
}

var tests = TestHarness()

var holdMachine = ShortcutStateMachine()
tests.check(holdMachine.handle(.pressed, mode: .hold) == .start, "UT-014 按住模式按下开始")
tests.check(holdMachine.handle(.pressed, mode: .hold) == .none, "UT-014 重复按下不重复开始")
tests.check(holdMachine.handle(.released, mode: .hold) == .stop, "UT-014 按住模式释放结束")

var toggleMachine = ShortcutStateMachine()
tests.check(toggleMachine.handle(.pressed, mode: .toggle) == .start, "UT-014 切换模式第一次按下开始")
tests.check(toggleMachine.handle(.released, mode: .toggle) == .none, "UT-014 切换模式释放无动作")
tests.check(toggleMachine.handle(.pressed, mode: .toggle) == .stop, "UT-014 切换模式第二次按下结束")
let legacyCombination = ShortcutConfiguration(
    keyCode: 49,
    modifiers: [.control, .shift],
    displayName: "Control + Shift + Space"
)
tests.check(ShortcutConfiguration.functionKey.isStandaloneFunctionKey, "UT-026 单独 Fn 配置可识别")
tests.check(!legacyCombination.isStandaloneFunctionKey, "UT-026 普通组合键不误判为 Fn")
tests.check(ShortcutConfiguration.default == .functionKey, "UT-032 全新偏好默认使用单独 Fn")
tests.check(!legacyCombination.isStandaloneFunctionKey, "UT-032 普通组合键继续使用全局组合键路径")

var initialAuthorizedRestart = AccessibilityPermissionRestartCoordinator(isAuthorized: true)
tests.check(
    initialAuthorizedRestart.updateAuthorization(true) == .none
        && initialAuthorizedRestart.state == .notRequired,
    "UT-060 启动时已授权不触发重启提示"
)

var permissionRestart = AccessibilityPermissionRestartCoordinator(isAuthorized: false)
tests.check(
    permissionRestart.updateAuthorization(false) == .none,
    "UT-060 仍未授权不触发重启提示"
)
tests.check(
    permissionRestart.updateAuthorization(true) == .presentAlert
        && permissionRestart.state == .promptRequired,
    "UT-060 未授权变为已授权触发一次重启提示"
)
tests.check(
    permissionRestart.updateAuthorization(true) == .none,
    "UT-060 重复刷新已授权状态不重复提示"
)
permissionRestart.deferRestart()
tests.check(
    permissionRestart.state == .pending
        && permissionRestart.updateAuthorization(true) == .none,
    "UT-061 选择稍后保留待重启且不重复提示"
)
tests.check(
    permissionRestart.shouldShowShortcutRestartNotice(isStandaloneFunctionKey: true)
        && !permissionRestart.shouldShowShortcutRestartNotice(isStandaloneFunctionKey: false),
    "UT-064 只有单独 Fn 显示待重启提醒"
)
tests.check(
    permissionRestart.beginRestart() == .launchApplication
        && permissionRestart.state == .restarting,
    "UT-062 立即重启先请求启动新实例"
)
tests.check(
    permissionRestart.beginRestart() == .none,
    "UT-062 重启发起中阻止重复请求"
)
tests.check(
    permissionRestart.completeRestart(succeeded: true) == .terminateCurrentApplication,
    "UT-062 新实例发起成功后才请求退出旧实例"
)

var failedRestart = AccessibilityPermissionRestartCoordinator(isAuthorized: false)
_ = failedRestart.updateAuthorization(true)
_ = failedRestart.beginRestart()
tests.check(
    failedRestart.completeRestart(succeeded: false) == .none
        && failedRestart.state == .failed,
    "UT-063 新实例发起失败时保留当前实例"
)
tests.check(
    failedRestart.beginRestart() == .launchApplication,
    "UT-063 重启失败后可以重试"
)

var reauthorizationRestart = AccessibilityPermissionRestartCoordinator(isAuthorized: false)
_ = reauthorizationRestart.updateAuthorization(true)
reauthorizationRestart.deferRestart()
tests.check(
    reauthorizationRestart.updateAuthorization(false) == .none
        && reauthorizationRestart.state == .notRequired
        && reauthorizationRestart.updateAuthorization(true) == .presentAlert,
    "UT-060 权限撤销后重新授权可再次提示"
)

let relaunchedAuthorizedRestart = AccessibilityPermissionRestartCoordinator(isAuthorized: true)
tests.check(
    relaunchedAuthorizedRestart.state == .notRequired,
    "UT-061 新进程已授权启动不会继承待重启状态"
)

tests.check(CrossApplicationTextInsertionOutcome.inserted.didWriteIntoTarget, "UT-032 AX 直写标记为已写入目标")
tests.check(CrossApplicationTextInsertionOutcome.pasted.didWriteIntoTarget, "UT-053 定向粘贴标记为已写入目标")
tests.check(CrossApplicationTextInsertionOutcome.typed.didWriteIntoTarget, "UT-032 定向 Unicode 输入标记为已写入目标")
tests.check(
    !CrossApplicationTextInsertionOutcome.notInserted.didWriteIntoTarget,
    "UT-041 无目标不误报已写入"
)
tests.check(
    !CrossApplicationTextInsertionOutcome.inserted.requiresManualPaste
        && !CrossApplicationTextInsertionOutcome.pasted.requiresManualPaste
        && !CrossApplicationTextInsertionOutcome.typed.requiresManualPaste
        && CrossApplicationTextInsertionOutcome.copiedToClipboard.requiresManualPaste
        && !CrossApplicationTextInsertionOutcome.notInserted.requiresManualPaste,
    "UT-053 只有仅复制到剪贴板时要求手动粘贴"
)
tests.check(
    CrossApplicationTextInsertionPlan.default.attempts == [
        .clipboardPaste,
        .unicodeTyping,
        .accessibilitySelectedText,
    ],
    "UT-053 跨应用写入优先定向粘贴再降级 Unicode 与 AX 直写"
)
tests.check(
    CrossApplicationTextTargetGate.canPostGlobalKeyboardEvent(
        expectedPID: 100,
        frontmostPID: 100
    ),
    "UT-053 仅当前台进程与捕获目标一致时允许发送全局键盘事件"
)
tests.check(
    !CrossApplicationTextTargetGate.canPostGlobalKeyboardEvent(
        expectedPID: 100,
        frontmostPID: 200
    ) && !CrossApplicationTextTargetGate.canPostGlobalKeyboardEvent(
        expectedPID: 100,
        frontmostPID: nil
    ),
    "UT-053 前台进程不一致或不可用时禁止发送全局键盘事件"
)

let qaSimulationArguments = [
    "VoiceInput",
    "--qa-defaults-suite", "VoiceInputQA.SimulatedInput",
    "--qa-simulated-input", "自动化模拟输入验收",
    "--qa-target-bundle-id", "com.apple.TextEdit",
    "--qa-simulation-delay-ms", "1500",
]
let qaSimulation = QASimulatedInputConfiguration(arguments: qaSimulationArguments)
tests.check(qaSimulation?.processingDelay == 0.25, "UT-101 QA 默认处理延迟保持 250ms")
tests.check(QASimulatedInputConfiguration(arguments: qaSimulationArguments + ["--qa-processing-delay-ms", "3000"])?.processingDelay == 3, "UT-101 QA 可延长处理态用于呼吸动画验收")
tests.check(QASimulatedInputConfiguration(arguments: qaSimulationArguments + ["--qa-processing-delay-ms", "-1"]) == nil, "UT-101 QA 拒绝负处理延迟")
tests.check(QASimulatedInputConfiguration(arguments: qaSimulationArguments + ["--qa-processing-delay-ms", "10001"]) == nil, "UT-101 QA 拒绝超过10秒处理延迟")
tests.check(
    qaSimulation?.text == "自动化模拟输入验收"
        && qaSimulation?.targetBundleIdentifier == "com.apple.TextEdit"
        && qaSimulation?.completionDelay == 1.5,
    "UT-034 隔离 QA 参数恢复模拟正文目标与延迟"
)
tests.check(
    QASimulatedInputConfiguration(arguments: [
        "VoiceInput", "--qa-simulated-input", "不得在生产域触发",
    ]) == nil,
    "UT-034 缺少隔离偏好域时忽略模拟入口"
)
tests.check(
    QASimulatedInputConfiguration(arguments: [
        "VoiceInput",
        "--qa-defaults-suite", "VoiceInputQA.EmptyInput",
        "--qa-simulated-input", "   ",
    ]) == nil,
    "UT-034 空模拟正文不会触发"
)
tests.check(
    QASimulatedInputConfiguration(arguments: [
        "VoiceInput",
        "--qa-defaults-suite", "VoiceInputQA.InvalidDelay",
        "--qa-simulated-input", "有效正文",
        "--qa-simulation-delay-ms", "10",
    ]) == nil,
    "UT-034 越界模拟延迟被拒绝"
)

tests.check(
    CompletionTextInputTargetPolicy.decide(current: .editable, hasCapturedTarget: true) == .current,
    "UT-035 完成时当前普通输入目标优先"
)
tests.check(
    CompletionTextInputTargetPolicy.decide(current: .secure, hasCapturedTarget: true) == .unavailable,
    "UT-041 完成时安全字段禁止写入且不降级剪贴板"
)
tests.check(
    CompletionTextInputTargetPolicy.decide(current: .unavailable, hasCapturedTarget: true) == .captured,
    "UT-035 当前目标不可用时回退开始目标"
)
tests.check(
    CompletionTextInputTargetPolicy.decide(current: .unavailable, hasCapturedTarget: false) == .unavailable,
    "UT-041 无可用目标时明确不可写入"
)
tests.check(
    CompletionTextInputTargetPolicy.decide(
        current: .editable,
        hasCapturedTarget: true,
        preferCapturedTarget: true
    ) == .captured,
    "UT-034 显式 QA 目标不被完成时前台输入框覆盖"
)
tests.check(
    CompletionTextInputTargetPolicy.decide(
        current: .editable,
        hasCapturedTarget: false,
        preferCapturedTarget: true
    ) == .unavailable,
    "UT-034 显式 QA 目标不存在时进入不可写入"
)

tests.check(
    ShortcutConfiguration.functionKey.effectiveMode(configuredMode: .hold) == .toggle,
    "UT-036 单独 Fn 固定使用按键切换"
)
tests.check(
    legacyCombination.effectiveMode(configuredMode: .hold) == .hold,
    "UT-036 普通组合键保留按住模式"
)
var functionKeyMachine = ShortcutStateMachine()
let functionKeyMode = ShortcutConfiguration.functionKey.effectiveMode(configuredMode: .hold)
tests.check(
    functionKeyMachine.handle(.pressed, mode: functionKeyMode) == .start
        && functionKeyMachine.handle(.released, mode: functionKeyMode) == .none
        && functionKeyMachine.handle(.pressed, mode: functionKeyMode) == .stop,
    "UT-036 Fn 第一次按下开始释放保持第二次按下结束"
)
let toggleDefaultsSuite = "VoiceInputQA.ToggleDefault.\(UUID().uuidString)"
defer { UserDefaults.standard.removePersistentDomain(forName: toggleDefaultsSuite) }
let toggleDefaults = UserDefaults(suiteName: toggleDefaultsSuite)!
tests.check(
    ShortcutConfigurationStore(defaults: toggleDefaults).loadMode() == .toggle,
    "UT-036 全新触发方式默认按键切换"
)

tests.check(LaunchAtLoginState.map(.enabled) == .enabled, "UT-015 映射已开启")
tests.check(LaunchAtLoginState.map(.notRegistered) == .disabled, "UT-015 映射已关闭")
tests.check(LaunchAtLoginState.map(.requiresApproval) == .requiresApproval, "UT-015 映射需确认")
tests.check(LaunchAtLoginState.map(.notFound) == .disabled, "UT-015 首次未发现服务映射为未注册")
tests.check(LaunchAtLoginState.failed("注册失败").isEnabled == false, "UT-015 失败不伪装开启")

tests.check(MicrophoneGate.canStartRecording(.authorized), "UT-016 已授权允许录音")
tests.check(!MicrophoneGate.canStartRecording(.notDetermined), "UT-016 未决定阻止录音")
tests.check(!MicrophoneGate.canStartRecording(.denied), "UT-016 已拒绝阻止录音")
tests.check(MicrophoneGate.action(for: .notDetermined) == .requestPermission, "UT-016 未决定提供授权动作")
tests.check(MicrophoneGate.action(for: .denied) == .openSystemSettings, "UT-016 已拒绝提供系统设置动作")

let endpointConfiguration = ModelEndpointConfiguration(
    asrBaseURL: "wss://example.com/asr",
    rewriteBaseURL: "https://example.com/v1"
)
tests.check(ModelEndpointConfiguration.isValidBaseURL(endpointConfiguration.asrBaseURL), "UT-017 接受 wss ASR 地址")
tests.check(ModelEndpointConfiguration.isValidBaseURL(endpointConfiguration.rewriteBaseURL), "UT-017 接受 https 改写地址")
tests.check(!ModelEndpointConfiguration.isValidBaseURL("http://example.com"), "UT-017 拒绝不安全 http 地址")
tests.check(!ModelEndpointConfiguration.isValidBaseURL("/relative/path"), "UT-017 拒绝相对地址")
tests.check(ModelConfiguration.default.rewrite == .doubaoSeed20Mini, "UT-053 新安装默认使用豆包 Seed 2.0 Mini 改写")
tests.check(
    ProcessingDurationFormatter.elapsed(seconds: -1) == "0.0 秒"
        && ProcessingDurationFormatter.elapsed(seconds: 0.04) == "0.0 秒"
        && ProcessingDurationFormatter.elapsed(seconds: 1.46) == "1.5 秒"
        && ProcessingDurationFormatter.total(seconds: 1.46) == "总耗时 1.5 秒",
    "UT-065 处理耗时使用非负连续口径并格式化为一位小数"
)
let aliyunAPIKeyURL = "https://help.aliyun.com/zh/model-studio/get-api-key/"
let doubaoSpeechAPIKeyURL = "https://console.volcengine.com/speech"
let arkAPIKeyURL = "https://console.volcengine.com/ark/region:ark+cn-beijing/apikey"
tests.check(
    ASRModel.qwen3ASRFlashRealtime.apiKeyHelp.url.absoluteString == aliyunAPIKeyURL
        && ASRModel.paraformerRealtimeV2.apiKeyHelp.url.absoluteString == aliyunAPIKeyURL
        && ASRModel.funASRRealtime.apiKeyHelp.url.absoluteString == aliyunAPIKeyURL
        && ASRModel.doubaoSeedASRRealtime.apiKeyHelp.url.absoluteString == doubaoSpeechAPIKeyURL
        && RewriteModel.qwenFlash.apiKeyHelp.url.absoluteString == aliyunAPIKeyURL
        && RewriteModel.qwenPlus.apiKeyHelp.url.absoluteString == aliyunAPIKeyURL
        && RewriteModel.doubaoSeed20Mini.apiKeyHelp.url.absoluteString == arkAPIKeyURL
        && ASRModel.doubaoSeedASRRealtime.apiKeyHelp.hoverText.contains("火山引擎豆包语音")
        && RewriteModel.doubaoSeed20Mini.apiKeyHelp.accessibilityLabel.contains("豆包 Seed 2.0 Mini"),
    "UT-066 全部模型映射到正确供应商官方 API Key 页面"
)
tests.check(
    ProcessingFeedback.finalizingRecognition.title == "正在处理"
        && ProcessingFeedback.rewriting.title == "正在改写"
        && ProcessingFeedback.finalizingRecognition.detail.isEmpty
        && ProcessingFeedback.completedRewrite.title == "已完成"
        && ProcessingFeedback.completedVerbatim.title == "输入完成"
        && ProcessingFeedback.completedWithOriginal.title == "已输入原声"
        && ProcessingFeedback.completedRewrite.detail.isEmpty
        && ProcessingFeedback.completedWithOriginal.detail == "改写不可用"
        && ProcessingFeedback.completedRewrite.isSuccessful
        && ProcessingFeedback.completedVerbatim.isSuccessful
        && !ProcessingFeedback.manualPaste.isSuccessful
        && ProcessingFeedback.manualPaste.detail == "请手动粘贴",
    "UT-067 处理反馈区分改写、原声、成功降级与仅复制警示，普通完成态不重复说明"
)
tests.check(
    ProcessingFeedback.finalizingRecognition.overlayStyle == .compactLoading
        && ProcessingFeedback.rewriting.overlayStyle == .compactLoading
        && ProcessingFeedback.finalizingRecognition.accessibilityLabel == "正在处理"
        && ProcessingFeedback.rewriting.accessibilityLabel == "正在改写",
    "UT-078 处理阶段共用外壳，改写阶段有准确可见文案与辅助功能标签"
)
tests.check(
    ProcessingFeedback.completedRewrite.overlayStyle == .compactSuccess
        && ProcessingFeedback.completedVerbatim.overlayStyle == .compactSuccess
        && ProcessingFeedback.completedRewrite.accessibilityLabel == "已完成"
        && ProcessingFeedback.completedVerbatim.accessibilityLabel == "输入完成",
    "UT-079 普通改写与原声模式成功统一使用同壳可见确认"
)
tests.check(
    ProcessingFeedback.finalizingRecognition.title == "正在处理"
        && ProcessingFeedback.rewriting.title == "正在改写"
        && ProcessingFeedback.completedRewrite.title == "已完成"
        && ProcessingFeedback.completedVerbatim.title == "输入完成"
        && ProcessingFeedback.finalizingRecognition.detail.isEmpty
        && ProcessingFeedback.rewriting.detail.isEmpty
        && ProcessingFeedback.completedRewrite.detail.isEmpty
        && ProcessingFeedback.completedVerbatim.detail.isEmpty,
    "UT-094 普通处理与完成状态使用统一可见精简文案"
)
tests.check(
    ProcessingFeedback.completedWithOriginal.overlayStyle == .detailed
        && ProcessingFeedback.completedWithOriginal.title == "已输入原声"
        && ProcessingFeedback.completedWithOriginal.detail == "改写不可用"
        && ProcessingFeedback.completedWithOriginal.accessibilityLabel == "改写不可用，已输入原声"
        && ProcessingFeedback.manualPaste.overlayStyle == .detailed
        && ProcessingFeedback.manualPaste.accessibilityLabel == "结果已复制，请手动粘贴",
    "UT-080 改写降级与仅复制保留准确说明和恢复动作"
)
tests.check(
    ProcessingFeedback.completedWithOriginal.overlayStyle == .detailed
        && ProcessingFeedback.completedWithOriginal.title == "已输入原声"
        && ProcessingFeedback.completedWithOriginal.detail == "改写不可用"
        && ProcessingFeedback.completedWithOriginal.accessibilityLabel == "改写不可用，已输入原声"
        && ProcessingFeedback.completedWithOriginal.isSuccessful
        && ProcessingFeedback.manualPaste.overlayStyle == .detailed
        && ProcessingFeedback.manualPaste.title == "结果已复制"
        && ProcessingFeedback.manualPaste.detail == "请手动粘贴"
        && ProcessingFeedback.manualPaste.accessibilityLabel == "结果已复制，请手动粘贴"
        && !ProcessingFeedback.manualPaste.isSuccessful,
    "UT-095 解释性结果保留详细反馈与准确成功语义"
)
tests.check(LocalModelConfiguration.default.rewrite.model == .doubaoSeed20Mini, "UT-053 缺少配置文件时默认使用豆包 Seed 2.0 Mini 改写")
tests.check(
    ModelEndpointConfiguration.default.rewriteBaseURL == RewriteModel.doubaoSeed20Mini.defaultBaseURL,
    "UT-053 全新端点配置与默认豆包模型一致"
)
tests.check(RewriteModel.doubaoSeed20Mini.provider == "火山方舟", "UT-053 豆包模型展示火山方舟提供方")
tests.check(
    RewriteModel.doubaoSeed20Mini.defaultBaseURL == "https://ark.cn-beijing.volces.com/api/v3",
    "UT-053 豆包模型使用火山方舟默认地址"
)
tests.check(RewriteModel.qwenFlash.provider == "阿里云百炼", "UT-053 千问模型继续展示阿里云百炼提供方")
let savedQwenRewrite = RewriteModelConnectionConfiguration(
    model: .qwenFlash,
    baseURL: "https://saved.example.com/compatible-mode/v1",
    apiKey: "saved-qwen-key"
)
let switchedToDoubaoRewrite = RewriteModelSwitchPolicy.configuration(
    selecting: .doubaoSeed20Mini,
    saved: savedQwenRewrite
)
tests.check(
    switchedToDoubaoRewrite.model == .doubaoSeed20Mini
        && switchedToDoubaoRewrite.baseURL == RewriteModel.doubaoSeed20Mini.defaultBaseURL
        && switchedToDoubaoRewrite.apiKey.isEmpty,
    "UT-056 选择未保存豆包模型时使用默认地址并清空跨提供方密钥"
)
let switchedBackToQwen = RewriteModelSwitchPolicy.configuration(
    selecting: .qwenFlash,
    saved: savedQwenRewrite
)
tests.check(switchedBackToQwen == savedQwenRewrite, "UT-056 切回已保存千问模型时恢复地址与密钥")
let switchedWithinQwen = RewriteModelSwitchPolicy.configuration(
    selecting: .qwenPlus,
    saved: savedQwenRewrite
)
tests.check(
    switchedWithinQwen.model == .qwenPlus
        && switchedWithinQwen.baseURL == savedQwenRewrite.baseURL
        && switchedWithinQwen.apiKey == savedQwenRewrite.apiKey,
    "UT-056 同一提供方切换模型时复用兼容地址与密钥"
)

let localConfigurationRoot = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputCoreTests.local-config.\(UUID().uuidString)", isDirectory: true)
let localConfigurationURL = localConfigurationRoot.appendingPathComponent("model-config.json")
defer { try? FileManager.default.removeItem(at: localConfigurationRoot) }
let localConfigurationStore = LocalModelConfigurationStore(fileURL: localConfigurationURL)
let localConfiguration = LocalModelConfiguration(
    asr: ASRModelConnectionConfiguration(
        model: .qwen3ASRFlashRealtime,
        baseURL: "wss://example.com/api-ws/v1/realtime",
        apiKey: "asr-local-test-key"
    ),
    rewrite: RewriteModelConnectionConfiguration(
        model: .qwenPlus,
        baseURL: "https://example.com/compatible-mode/v1",
        apiKey: "rewrite-local-test-key",
        systemPrompt: RewritePromptConfiguration.defaultText
    )
)
try localConfigurationStore.save(localConfiguration)
let loadedLocalConfiguration = try localConfigurationStore.load()
tests.check(loadedLocalConfiguration == localConfiguration, "UT-017 本地 JSON 完整恢复双阶段配置")
var independentlyUpdatedConfiguration = loadedLocalConfiguration
independentlyUpdatedConfiguration.asr.model = .paraformerRealtimeV2
try localConfigurationStore.save(independentlyUpdatedConfiguration)
var reloadedIndependentConfiguration = try localConfigurationStore.load()
tests.check(reloadedIndependentConfiguration.asr.model == .paraformerRealtimeV2, "UT-013 保存 ASR 模型")
tests.check(reloadedIndependentConfiguration.rewrite.model == .qwenPlus, "UT-013 保存 ASR 不覆盖改写模型")
reloadedIndependentConfiguration.rewrite.model = .qwenFlash
try localConfigurationStore.save(reloadedIndependentConfiguration)
let reloadedRewriteConfiguration = try localConfigurationStore.load()
tests.check(reloadedRewriteConfiguration.asr.model == .paraformerRealtimeV2, "UT-013 保存改写不覆盖 ASR 模型")
tests.check(reloadedRewriteConfiguration.rewrite.model == .qwenFlash, "UT-013 保存改写模型")
let stageOnlyASR = ASRModelConnectionConfiguration(
    model: .qwen3ASRFlashRealtime,
    baseURL: "wss://stage-only.example.com/api-ws/v1/realtime",
    apiKey: "stage-only-asr-key"
)
try localConfigurationStore.save(asr: stageOnlyASR)
let afterASRStageSave = try LocalModelConfigurationStore(fileURL: localConfigurationURL).load()
tests.check(afterASRStageSave.asr == stageOnlyASR, "UT-052 单独保存 ASR 阶段")
tests.check(
    afterASRStageSave.rewrite == reloadedRewriteConfiguration.rewrite,
    "UT-052 保存 ASR 不覆盖已保存改写阶段"
)
let stageOnlyRewrite = RewriteModelConnectionConfiguration(
    model: .qwenPlus,
    baseURL: "https://stage-only.example.com/compatible-mode/v1",
    apiKey: "stage-only-rewrite-key",
    systemPrompt: RewritePromptConfiguration.defaultText
)
try localConfigurationStore.save(rewrite: stageOnlyRewrite)
let afterRewriteStageSave = try LocalModelConfigurationStore(fileURL: localConfigurationURL).load()
tests.check(afterRewriteStageSave.asr == stageOnlyASR, "UT-052 保存改写不覆盖已保存 ASR 阶段")
tests.check(afterRewriteStageSave.rewrite == stageOnlyRewrite, "UT-052 单独保存改写阶段")
let localFileAttributes = try FileManager.default.attributesOfItem(atPath: localConfigurationURL.path)
let localDirectoryAttributes = try FileManager.default.attributesOfItem(atPath: localConfigurationRoot.path)
tests.check((localFileAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600, "UT-052 阶段保存后配置文件权限为 0600")
tests.check((localDirectoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700, "UT-052 阶段保存后配置目录权限为 0700")
let persistedLocalJSON = try String(contentsOf: localConfigurationURL, encoding: .utf8)
tests.check(
    persistedLocalJSON.contains("stage-only-asr-key") && persistedLocalJSON.contains("stage-only-rewrite-key"),
    "API-005 阶段配置通过真实 JSON 重启恢复"
)
let removedASRConfiguration = try localConfigurationStore.removeAPIKey(for: .asr)
tests.check(removedASRConfiguration.asr.apiKey.isEmpty, "UT-017 单独移除 ASR API Key")
tests.check(removedASRConfiguration.rewrite.apiKey == "stage-only-rewrite-key", "UT-017 移除 ASR 不影响改写 API Key")

let asrValidationRequest = try ModelValidationRequestBuilder.asrRequest(
    baseURL: "wss://example.com/api-ws/v1/realtime",
    modelID: "qwen3-asr-flash-realtime",
    apiKey: "asr-request-key"
)
tests.check(asrValidationRequest.url?.query?.contains("model=qwen3-asr-flash-realtime") == true, "UT-020 ASR 验证 URL 包含模型参数")
tests.check(asrValidationRequest.value(forHTTPHeaderField: "Authorization") == "Bearer asr-request-key", "UT-020 ASR 验证使用 Bearer Token")
let migratedASRRequest = try ModelValidationRequestBuilder.asrRequest(
    baseURL: "wss://workspace.cn-beijing.maas.aliyuncs.com/api-ws/v1/inference",
    modelID: "qwen3-asr-flash-realtime",
    apiKey: "asr-request-key"
)
tests.check(migratedASRRequest.url?.path == "/api-ws/v1/realtime", "UT-027 Qwen3 旧 inference 终点定向迁移到 realtime")
tests.check(migratedASRRequest.url?.host == "workspace.cn-beijing.maas.aliyuncs.com", "UT-027 ASR 终点迁移保留 Workspace host")
let normalizedMigratedASRBaseURL = try ModelValidationRequestBuilder.normalizedASRBaseURL(
    baseURL: "wss://workspace.cn-beijing.maas.aliyuncs.com/api-ws/v1/inference",
    modelID: "qwen3-asr-flash-realtime"
)
tests.check(!normalizedMigratedASRBaseURL.hasSuffix("?"), "UT-027 ASR 终点迁移不产生空查询标记")
tests.check(migratedASRRequest.value(forHTTPHeaderField: "OpenAI-Beta") == "realtime=v1", "UT-027 Qwen3 握手包含 realtime 协议头")
let sessionUpdateText: String = try QwenRealtimeASRMessageBuilder.sessionUpdate()
let sessionUpdateData = Data(sessionUpdateText.utf8)
let sessionUpdateObject = try JSONSerialization.jsonObject(with: sessionUpdateData) as? [String: Any]
let sessionUpdatePayload = sessionUpdateObject?["session"] as? [String: Any]
tests.check(sessionUpdateObject?["type"] as? String == "session.update", "UT-030 ASR 首帧为 session.update 文本消息")
tests.check(sessionUpdatePayload?["modalities"] == nil, "UT-030 ASR 会话不发送服务端未声明的 modalities 字段")
tests.check(sessionUpdatePayload?["sample_rate"] as? Int == 16_000, "UT-030 ASR 会话声明 16 kHz PCM")
let audioAppendText: String = try QwenRealtimeASRMessageBuilder.audioAppend(Data([0x01, 0x02]))
let audioAppendObject = try JSONSerialization.jsonObject(with: Data(audioAppendText.utf8)) as? [String: Any]
tests.check(audioAppendObject?["type"] as? String == "input_audio_buffer.append", "UT-030 音频追加事件也编码为文本消息")
let commitText: String = try QwenRealtimeASRMessageBuilder.commit()
let finishText: String = try QwenRealtimeASRMessageBuilder.finish()
tests.check(!commitText.isEmpty && !finishText.isEmpty, "UT-030 提交与结束事件均编码为文本消息")
var asrSendGate = QwenRealtimeASRSendGate()
let firstBufferedAudio = Data([0x01, 0x02])
let secondBufferedAudio = Data([0x03, 0x04])
tests.check(asrSendGate.append(firstBufferedAudio).isEmpty, "UT-027 session.updated 前缓冲第一块音频")
tests.check(asrSendGate.append(secondBufferedAudio).isEmpty, "UT-027 session.updated 前缓冲第二块音频")
tests.check(asrSendGate.requestFinish().isEmpty, "UT-027 会话就绪前结束请求不越过音频")
let readyActions = asrSendGate.markSessionUpdated()
tests.check(
    readyActions == [.audio(firstBufferedAudio), .audio(secondBufferedAudio), .commit, .finish],
    "UT-027 会话就绪后按音频采集顺序再提交并结束"
)
tests.check(asrSendGate.append(Data([0x05, 0x06])).isEmpty, "UT-027 结束请求后丢弃迟到音频块")

tests.check(
    ASRModel.supportedLiveInputCases == [.qwen3ASRFlashRealtime, .doubaoSeedASRRealtime],
    "UT-054 ASR 支持列表包含千问与豆包正式模型"
)
tests.check(
    ModelConfiguration.default.asr == .qwen3ASRFlashRealtime,
    "UT-054 新安装仍默认使用千问实时 ASR"
)
tests.check(
    ASRModel.qwen3ASRFlashRealtime.selectionLabel.contains(ASRModel.qwen3ASRFlashRealtime.rawValue)
        && ASRModel.doubaoSeedASRRealtime.selectionLabel.contains(ASRModel.doubaoSeedASRRealtime.rawValue)
        && RewriteModel.qwenFlash.selectionLabel.contains(RewriteModel.qwenFlash.rawValue)
        && RewriteModel.qwenPlus.selectionLabel.contains(RewriteModel.qwenPlus.rawValue),
    "UT-054 模型选择名称同时包含产品名与精确模型标识"
)
tests.check(
    ASRModel.doubaoSeedASRRealtime.provider == "火山引擎豆包语音"
        && ASRModel.doubaoSeedASRRealtime.defaultBaseURL == "wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async",
    "UT-054 豆包模型元数据对应 2.0 小时版正式端点"
)

let switchedToDoubaoASR = ASRModelSwitchPolicy.switching(
    from: ASRModelConnectionConfiguration(
        model: .qwen3ASRFlashRealtime,
        baseURL: "wss://custom-qwen.example/api-ws/v1/realtime",
        apiKey: "qwen-secret"
    ),
    to: .doubaoSeedASRRealtime
)
tests.check(
    switchedToDoubaoASR.model == .doubaoSeedASRRealtime
        && switchedToDoubaoASR.baseURL == ASRModel.doubaoSeedASRRealtime.defaultBaseURL
        && switchedToDoubaoASR.apiKey.isEmpty,
    "UT-055 跨供应商切换更新默认地址并清空密钥"
)
let unchangedDoubao = ASRModelSwitchPolicy.switching(
    from: ASRModelConnectionConfiguration(
        model: .doubaoSeedASRRealtime,
        baseURL: "wss://custom-doubao.example/api/v3/sauc/bigmodel_async",
        apiKey: "doubao-secret"
    ),
    to: .doubaoSeedASRRealtime
)
tests.check(
    unchangedDoubao.baseURL == "wss://custom-doubao.example/api/v3/sauc/bigmodel_async"
        && unchangedDoubao.apiKey == "doubao-secret",
    "UT-055 重选当前模型保留未保存地址与密钥"
)

let doubaoASRValidationRequest = try ModelValidationRequestBuilder.asrRequest(
    baseURL: ASRModel.doubaoSeedASRRealtime.defaultBaseURL,
    model: .doubaoSeedASRRealtime,
    apiKey: "doubao-request-key"
)
tests.check(
    doubaoASRValidationRequest.url?.absoluteString == ASRModel.doubaoSeedASRRealtime.defaultBaseURL,
    "UT-055 豆包验证使用正式优化双向流式地址"
)
tests.check(
    doubaoASRValidationRequest.value(forHTTPHeaderField: "X-Api-Key") == "doubao-request-key"
        && doubaoASRValidationRequest.value(forHTTPHeaderField: "X-Api-Resource-Id") == ASRModel.doubaoSeedASRRealtime.rawValue
        && doubaoASRValidationRequest.value(forHTTPHeaderField: "X-Api-Sequence") == "-1"
        && doubaoASRValidationRequest.value(forHTTPHeaderField: "X-Api-Request-Id")?.isEmpty == false
        && doubaoASRValidationRequest.value(forHTTPHeaderField: "X-Api-Connect-Id")?.isEmpty == false,
    "UT-055 豆包验证使用新版控制台鉴权与资源追踪头"
)
tests.check(
    doubaoASRValidationRequest.value(forHTTPHeaderField: "Authorization") == nil
        && doubaoASRValidationRequest.value(forHTTPHeaderField: "OpenAI-Beta") == nil,
    "UT-055 豆包请求不携带千问鉴权头"
)
let providerAwareQwenRequest = try ModelValidationRequestBuilder.asrRequest(
    baseURL: "wss://example.com/api-ws/v1/realtime",
    model: .qwen3ASRFlashRealtime,
    apiKey: "qwen-request-key"
)
tests.check(
    providerAwareQwenRequest.value(forHTTPHeaderField: "Authorization") == "Bearer qwen-request-key"
        && providerAwareQwenRequest.value(forHTTPHeaderField: "X-Api-Key") == nil,
    "UT-055 千问请求继续只使用 Bearer 鉴权"
)

let gzipSource = Data("豆包协议压缩往返".utf8)
let gzipEncoded = try DoubaoGzip.compress(gzipSource)
let gzipDecoded = try DoubaoGzip.decompress(gzipEncoded)
tests.check(
    gzipEncoded.prefix(2) == Data([0x1f, 0x8b])
        && gzipDecoded == gzipSource,
    "UT-056 豆包 Gzip 产生标准头并可无损解压"
)
let doubaoInitialFrame = try DoubaoASRFrameBuilder.initialRequest()
tests.check(
    Array(doubaoInitialFrame.prefix(4)) == [0x11, 0x10, 0x11, 0x00],
    "UT-056 豆包初始化帧声明 V1 JSON Gzip"
)
let initialPayloadSize = doubaoInitialFrame.dropFirst(4).prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
let initialPayload = doubaoInitialFrame.dropFirst(8)
let initialObject = try JSONSerialization.jsonObject(
    with: DoubaoGzip.decompress(Data(initialPayload))
) as? [String: Any]
let initialAudio = initialObject?["audio"] as? [String: Any]
let initialRequestObject = initialObject?["request"] as? [String: Any]
tests.check(
    initialPayloadSize == initialPayload.count
        && initialAudio?["format"] as? String == "pcm"
        && initialAudio?["rate"] as? Int == 16_000
        && initialAudio?["bits"] as? Int == 16
        && initialAudio?["channel"] as? Int == 1
        && initialRequestObject?["model_name"] as? String == "bigmodel"
        && initialRequestObject?["enable_nonstream"] as? Bool == true,
    "UT-056 豆包初始化负载声明生产音频与二遍识别参数"
)
let ordinaryAudioFrame = try DoubaoASRFrameBuilder.audioPacket(Data([0x01, 0x02]), isFinal: false)
let finalAudioFrame = try DoubaoASRFrameBuilder.audioPacket(Data([0x03, 0x04]), isFinal: true)
tests.check(
    Array(ordinaryAudioFrame.prefix(4)) == [0x11, 0x20, 0x01, 0x00]
        && Array(finalAudioFrame.prefix(4)) == [0x11, 0x22, 0x01, 0x00],
    "UT-056 豆包普通与最后音频帧只在 flags 上区分"
)

func doubaoServerResponse(_ object: [String: Any], flags: UInt8) throws -> Data {
    let json = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    let payload = try DoubaoGzip.compress(json)
    var data = Data([0x11, 0x90 | flags, 0x11, 0x00])
    data.append(contentsOf: [0x00, 0x00, 0x00, 0x01])
    let size = UInt32(payload.count)
    data.append(contentsOf: [
        UInt8((size >> 24) & 0xff), UInt8((size >> 16) & 0xff),
        UInt8((size >> 8) & 0xff), UInt8(size & 0xff),
    ])
    data.append(payload)
    return data
}

let doubaoReady = try DoubaoASRFrameParser.parse(doubaoServerResponse([:], flags: 0x01))
let doubaoPartial = try DoubaoASRFrameParser.parse(
    doubaoServerResponse(["result": ["text": "今天下午"]], flags: 0x01)
)
let doubaoCompleted = try DoubaoASRFrameParser.parse(
    doubaoServerResponse(["result": ["text": "今天下午三点开会"]], flags: 0x03)
)
tests.check(doubaoReady == .ready, "UT-057 豆包空初始化响应映射会话就绪")
tests.check(doubaoPartial == .partial("今天下午"), "UT-057 豆包全量中间文本映射增量结果")
tests.check(doubaoCompleted == .completed("今天下午三点开会"), "UT-057 豆包最后响应映射最终结果")
var doubaoErrorFrame = Data([0x11, 0xf0, 0x00, 0x00])
doubaoErrorFrame.append(contentsOf: [0x00, 0x00, 0x01, 0x93])
let doubaoErrorMessage = Data("resource not granted".utf8)
let doubaoErrorSize = UInt32(doubaoErrorMessage.count)
doubaoErrorFrame.append(contentsOf: [
    UInt8((doubaoErrorSize >> 24) & 0xff), UInt8((doubaoErrorSize >> 16) & 0xff),
    UInt8((doubaoErrorSize >> 8) & 0xff), UInt8(doubaoErrorSize & 0xff),
])
doubaoErrorFrame.append(doubaoErrorMessage)
let parsedDoubaoError = try DoubaoASRFrameParser.parse(doubaoErrorFrame)
tests.check(
    parsedDoubaoError == .failed(code: 403, message: "resource not granted"),
    "UT-057 豆包错误帧保留错误码供脱敏映射"
)
do {
    _ = try DoubaoASRFrameParser.parse(Data([0x11, 0x91]))
    tests.check(false, "UT-057 截断豆包帧应失败")
} catch {
    tests.check(error as? DoubaoASRProtocolError == .truncatedFrame, "UT-057 截断豆包帧稳定失败且不越界")
}

var doubaoSendGate = DoubaoRealtimeASRSendGate(packetSize: 3_200)
let doubaoAudioBytes = Data((0..<9_600).map { UInt8($0 % 251) })
tests.check(doubaoSendGate.append(Data(doubaoAudioBytes.prefix(1_600))).isEmpty, "UT-058 豆包会话就绪前缓存不足一包音频")
tests.check(
    doubaoSendGate.append(Data(doubaoAudioBytes.dropFirst(1_600).prefix(4_800))).isEmpty,
    "UT-058 豆包会话就绪前不发送完整音频包"
)
let doubaoReadyActions = doubaoSendGate.markSessionReady()
tests.check(
    doubaoReadyActions == [
        .audio(Data(doubaoAudioBytes.prefix(1_600)), isFinal: false),
        .audio(Data(doubaoAudioBytes.dropFirst(1_600).prefix(3_200)), isFinal: false),
        .audio(Data(doubaoAudioBytes.dropFirst(4_800).prefix(1_600)), isFinal: false),
    ],
    "UT-058 豆包会话就绪后立即按序发送全部缓存且不等待凑包"
)
let doubaoNextActions = doubaoSendGate.append(Data(doubaoAudioBytes.dropFirst(6_400)))
tests.check(
    doubaoNextActions == [.audio(Data(doubaoAudioBytes.suffix(3_200)), isFinal: false)],
    "UT-058 豆包新音频到达时立即发送当前包"
)
tests.check(
    doubaoSendGate.requestFinish() == [.audio(Data(), isFinal: true)],
    "UT-058 豆包结束时发送空 final 且不重复尾音"
)
tests.check(doubaoSendGate.append(Data([0x01])).isEmpty, "UT-058 豆包结束请求后丢弃迟到音频")
tests.check(DoubaoASRSessionDecision.decision(for: doubaoReady) == .ready, "UT-059 豆包初始化响应只打开音频门禁")
tests.check(DoubaoASRSessionDecision.decision(for: doubaoPartial) == .transcript("今天下午"), "UT-059 豆包增量结果更新实时文字")
tests.check(DoubaoASRSessionDecision.decision(for: doubaoCompleted) == .completed("今天下午三点开会"), "UT-059 豆包最终结果完成会话")
tests.check(
    DoubaoASRSessionDecision.decision(for: .completed("   ")) == .failed,
    "UT-059 豆包空最终结果不得进入改写"
)

let doubaoConfigurationRoot = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputCoreTests.doubao-config.\(UUID().uuidString)", isDirectory: true)
let doubaoConfigurationURL = doubaoConfigurationRoot.appendingPathComponent("model-config.json")
defer { try? FileManager.default.removeItem(at: doubaoConfigurationRoot) }
let doubaoConfigurationStore = LocalModelConfigurationStore(fileURL: doubaoConfigurationURL)
let qwenRewriteBaseline = LocalModelConfiguration(
    asr: LocalModelConfiguration.default.asr,
    rewrite: RewriteModelConnectionConfiguration(
        model: .qwenFlash,
        baseURL: RewriteModel.qwenFlash.defaultBaseURL,
        apiKey: "qwen-rewrite-placeholder-key",
        systemPrompt: RewritePromptConfiguration.defaultText
    )
)
try doubaoConfigurationStore.save(qwenRewriteBaseline)
let persistedDoubaoConfiguration = try doubaoConfigurationStore.save(asr: ASRModelConnectionConfiguration(
    model: .doubaoSeedASRRealtime,
    baseURL: ASRModel.doubaoSeedASRRealtime.defaultBaseURL,
    apiKey: "doubao-placeholder-key"
))
let reloadedDoubaoConfiguration = try LocalModelConfigurationStore(fileURL: doubaoConfigurationURL).load()
let doubaoConfigurationAttributes = try FileManager.default.attributesOfItem(atPath: doubaoConfigurationURL.path)
let doubaoDirectoryAttributes = try FileManager.default.attributesOfItem(atPath: doubaoConfigurationRoot.path)
tests.check(
    persistedDoubaoConfiguration.asr.model == .doubaoSeedASRRealtime
        && reloadedDoubaoConfiguration.asr == persistedDoubaoConfiguration.asr
        && reloadedDoubaoConfiguration.rewrite == qwenRewriteBaseline.rewrite,
    "UT-060 豆包配置往返且不覆盖千问 Flash 改写"
)
tests.check(
    (doubaoConfigurationAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600
        && (doubaoDirectoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700,
    "API-012 豆包配置真实文件保持 0600 与 0700 权限"
)

let rewriteValidationRequest = try ModelValidationRequestBuilder.rewriteRequest(
    baseURL: RewriteModel.qwenPlus.defaultBaseURL + "/",
    model: .qwenPlus,
    apiKey: "rewrite-request-key"
)
tests.check(rewriteValidationRequest.httpMethod == "POST", "UT-020 改写验证使用 POST")
tests.check(rewriteValidationRequest.url?.path.hasSuffix("/chat/completions") == true, "UT-020 改写验证使用 chat/completions")
tests.check(rewriteValidationRequest.value(forHTTPHeaderField: "Authorization") == "Bearer rewrite-request-key", "UT-020 改写验证使用 Bearer Token")
let rewriteBody = try JSONSerialization.jsonObject(with: rewriteValidationRequest.httpBody ?? Data()) as? [String: Any]
tests.check(rewriteBody?["model"] as? String == "qwen-plus", "UT-020 改写验证请求包含模型 ID")
tests.check(rewriteBody?["max_tokens"] as? Int == 1, "UT-020 改写验证只请求一个 token")
tests.check(rewriteBody?["enable_thinking"] as? Bool == false, "UT-038 改写验证显式关闭千问思考模式")
tests.check(rewriteBody?["thinking"] == nil, "UT-055 千问验证不发送豆包思考字段")
let doubaoRewriteValidationRequest = try ModelValidationRequestBuilder.rewriteRequest(
    baseURL: RewriteModel.doubaoSeed20Mini.defaultBaseURL,
    model: .doubaoSeed20Mini,
    apiKey: "doubao-request-key"
)
let doubaoValidationBody = try JSONSerialization.jsonObject(with: doubaoRewriteValidationRequest.httpBody ?? Data()) as? [String: Any]
let doubaoValidationThinking = doubaoValidationBody?["thinking"] as? [String: Any]
tests.check(
    doubaoRewriteValidationRequest.url?.path == "/api/v3/chat/completions"
        && doubaoValidationBody?["model"] as? String == RewriteModel.doubaoSeed20Mini.rawValue,
    "UT-055 豆包验证使用火山方舟 Chat Completions 地址和固定模型 ID"
)
tests.check(
    doubaoValidationThinking?["type"] as? String == "disabled"
        && doubaoValidationBody?["enable_thinking"] == nil,
    "UT-055 豆包验证只发送火山方舟关闭思考字段"
)
let validRewriteResponse = Data(#"{"id":"chatcmpl-test","object":"chat.completion","choices":[]}"#.utf8)
let invalidRewriteResponse = Data(#"{"ok":true}"#.utf8)
tests.check(ModelValidationRequestBuilder.isValidRewriteResponse(validRewriteResponse), "UT-020 接受真实 chat.completion 响应结构")
tests.check(!ModelValidationRequestBuilder.isValidRewriteResponse(invalidRewriteResponse), "UT-020 拒绝无关服务的伪成功响应")
let authenticationError = ModelValidationRequestBuilder.errorMessage(forHTTPStatus: 401)
tests.check(authenticationError.contains("API Key") && !authenticationError.contains("request-key"), "UT-020 鉴权错误可行动且不泄露密钥")
tests.check(ModelValidationRequestBuilder.errorMessage(forHTTPStatus: 429).contains("频繁"), "UT-020 限流错误可行动")

let preferenceSuiteName = "VoiceInputCoreTests.preferences.\(UUID().uuidString)"
let preferenceDefaults = UserDefaults(suiteName: preferenceSuiteName)!
defer { preferenceDefaults.removePersistentDomain(forName: preferenceSuiteName) }
let preferenceStore = ProductPreferencesStore(defaults: preferenceDefaults)
tests.check(preferenceStore.load().appearance == .system, "UT-THEME-01 旧配置缺少外观时跟随系统")
preferenceDefaults.set("unknown", forKey: ProductPreferencesStore.appearanceKey)
tests.check(preferenceStore.load().appearance == .system, "UT-THEME-01 未知外观值安全回退到跟随系统")
for appearance in AppAppearance.allCases {
    var themedPreferences = ProductPreferences.default
    themedPreferences.appearance = appearance
    themedPreferences.writingMode = .verbatim
    themedPreferences.completionSoundEnabled = false
    preferenceStore.save(themedPreferences)
    let reloaded = ProductPreferencesStore(defaults: preferenceDefaults).load()
    tests.check(reloaded == themedPreferences, "UT-THEME-02 \(appearance.displayName)重载后保留主题及其他偏好")
}
preferenceDefaults.removePersistentDomain(forName: preferenceSuiteName)
tests.check(preferenceStore.load().completionSoundEnabled, "UT-201 完成提示音默认开启")
var soundPreferences = preferenceStore.load()
soundPreferences.completionSoundEnabled = false
preferenceStore.save(soundPreferences)
tests.check(!preferenceStore.load().completionSoundEnabled, "UT-201 关闭提示音可持久化")
soundPreferences.completionSoundEnabled = true
preferenceStore.save(soundPreferences)
tests.check(preferenceStore.load().completionSoundEnabled, "UT-201 重新开启提示音可持久化")
var soundGate = CompletionSoundGate()
for outcome: CrossApplicationTextInsertionOutcome in [.inserted, .pasted, .typed] {
    soundGate.prepare(outcome: outcome, enabled: true)
    tests.check(soundGate.consume(), "UT-201 真实写入准备完成音 \(outcome)")
    tests.check(!soundGate.consume(), "UT-201 重复呈现不重复响 \(outcome)")
}
for outcome: CrossApplicationTextInsertionOutcome in [.copiedToClipboard, .notInserted] {
    soundGate.prepare(outcome: outcome, enabled: true)
    tests.check(!soundGate.consume(), "UT-201 未写入不响 \(outcome)")
}
soundGate.prepare(outcome: .inserted, enabled: false)
tests.check(!soundGate.consume(), "UT-201 禁用时成功也不响")
soundGate.prepare(outcome: .inserted, enabled: true)
soundGate.cancel()
tests.check(!soundGate.consume(), "UT-201 新录音或取消清除旧提示音")
var preferences = ProductPreferences.default
preferences.writingMode = .verbatim
preferences.historyEnabled = true
preferences.waveformSensitivity = .high
tests.check((try? preferences.addDictionaryWord(" voice input ")) == true, "UT-018 添加并清理个人词条")
tests.check((try? preferences.addDictionaryWord("voice input")) == nil, "UT-018 拒绝重复个人词条")
tests.check((try? preferences.addDictionaryWord("   ")) == nil, "UT-018 拒绝空白个人词条")
preferenceStore.save(preferences)
let loadedPreferences = preferenceStore.load()
tests.check(loadedPreferences.writingMode == .verbatim, "UT-018 输出模式持久化")
tests.check(loadedPreferences.historyEnabled, "UT-018 完整历史开关持久化")
tests.check(loadedPreferences.dictionaryWords.contains("voice input"), "UT-018 个人词典持久化")
tests.check(loadedPreferences.waveformSensitivity == .high, "UT-040 音量反馈灵敏度持久化")
var removedPreferences = loadedPreferences
removedPreferences.removeDictionaryWord("voice input")
tests.check(!removedPreferences.dictionaryWords.contains("voice input"), "UT-018 删除词条不残留")

let silentLevel = AudioLevelNormalizer.normalize(rms: 0)
let lowLevel = AudioLevelNormalizer.normalize(rms: 0.005)
let mediumLevel = AudioLevelNormalizer.normalize(rms: 0.05)
let highLevel = AudioLevelNormalizer.normalize(rms: 0.5)
tests.check((0...1).contains(silentLevel) && (0...1).contains(highLevel), "UT-019 音量映射限制在 0 到 1")
tests.check(silentLevel < lowLevel && lowLevel < mediumLevel && mediumLevel < highLevel, "UT-019 音量越高映射越高")
let lowSensitivityLevel = AudioLevelNormalizer.normalize(rms: 0.05, sensitivity: .low)
let standardSensitivityLevel = AudioLevelNormalizer.normalize(rms: 0.05, sensitivity: .standard)
let highSensitivityLevel = AudioLevelNormalizer.normalize(rms: 0.05, sensitivity: .high)
tests.check(
    lowSensitivityLevel < standardSensitivityLevel && standardSensitivityLevel < highSensitivityLevel,
    "UT-040 同一音量按低标准高档逐级增强显示"
)
let emptySensitivitySuite = "VoiceInputCoreTests.waveform-default.\(UUID().uuidString)"
let emptySensitivityDefaults = UserDefaults(suiteName: emptySensitivitySuite)!
defer { emptySensitivityDefaults.removePersistentDomain(forName: emptySensitivitySuite) }
tests.check(
    ProductPreferencesStore(defaults: emptySensitivityDefaults).load().waveformSensitivity == .low,
    "UT-040 缺少偏好键时默认使用低灵敏度"
)
var waveform = WaveformBuffer(capacity: 3)
waveform.append(0.1)
waveform.append(0.2)
waveform.append(0.3)
waveform.append(0.9)
tests.check(waveform.samples == [0.2, 0.3, 0.9], "UT-019 声纹只保留最近时间序列")
waveform.reset()
tests.check(waveform.samples.isEmpty, "UT-019 停止后清空声纹")

let historyRoot = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputCoreTests.history.\(UUID().uuidString)", isDirectory: true)
let historyURL = historyRoot.appendingPathComponent("input-history.json")
defer { try? FileManager.default.removeItem(at: historyRoot) }
let historyStore = LocalInputHistoryStore(fileURL: historyURL)
let olderEntry = InputHistoryEntry(
    id: UUID(),
    timestamp: Date(timeIntervalSince1970: 1_700_000_000),
    rewrittenText: "第一条最终结果",
    rawText: "嗯，第一条原声结果",
    removedTokens: ["嗯"]
)
let newerEntry = InputHistoryEntry(
    id: UUID(),
    timestamp: Date(timeIntervalSince1970: 1_700_000_100),
    rewrittenText: "第二条最终结果",
    rawText: "那个，第二条原声结果",
    removedTokens: ["那个"]
)
try historyStore.append(olderEntry)
try historyStore.append(newerEntry)
let reloadedHistory = try LocalInputHistoryStore(fileURL: historyURL).load()
tests.check(reloadedHistory.map(\.id) == [newerEntry.id, olderEntry.id], "UT-021 历史按完成时间倒序恢复")
tests.check(reloadedHistory.first?.rewrittenText == "第二条最终结果", "UT-021 最终结果正文不丢失")
let historyFileAttributes = try FileManager.default.attributesOfItem(atPath: historyURL.path)
let historyDirectoryAttributes = try FileManager.default.attributesOfItem(atPath: historyRoot.path)
tests.check((historyFileAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600, "UT-021 历史文件权限为 0600")
tests.check((historyDirectoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700, "UT-021 历史目录权限为 0700")
try historyStore.remove(id: newerEntry.id)
let historyAfterRemoval = try historyStore.load()
tests.check(historyAfterRemoval == [olderEntry], "UT-021 撤销最新记录后显示下一条")

let syntheticHistoryRoot = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputCoreTests.synthetic-history.\(UUID().uuidString)", isDirectory: true)
let syntheticHistoryURL = syntheticHistoryRoot.appendingPathComponent("input-history.json")
defer { try? FileManager.default.removeItem(at: syntheticHistoryRoot) }
let syntheticHistoryStore = LocalInputHistoryStore(fileURL: syntheticHistoryURL)
let legacySyntheticEntry = InputHistoryEntry(
    timestamp: Date(timeIntervalSince1970: 1_700_000_200),
    rewrittenText: "最终输入已经写入历史页面，并会按照完整本地历史设置决定是否保存在本机。",
    rawText: "嗯，最终输入已经写入历史页面，然后呢，会按照完整本地历史设置决定是否保存在本机。",
    removedTokens: ["嗯", "然后呢"]
)
let legitimateHistoryEntry = InputHistoryEntry(
    timestamp: Date(timeIntervalSince1970: 1_700_000_300),
    rewrittenText: "这是一条真实语音结果。",
    rawText: "这是一条真实语音结果。",
    removedTokens: []
)
try syntheticHistoryStore.append(legacySyntheticEntry)
try syntheticHistoryStore.append(legitimateHistoryEntry)
let syntheticHistoryDataBeforeRead = try Data(contentsOf: syntheticHistoryURL)
let visibleHistoryEntries = LegacySyntheticHistoryPolicy.visibleEntries(try syntheticHistoryStore.load())
let syntheticHistoryDataAfterRead = try Data(contentsOf: syntheticHistoryURL)
tests.check(visibleHistoryEntries.map(\.id) == [legitimateHistoryEntry.id], "UT-029 已知固定验收记录不进入可见历史")
tests.check(syntheticHistoryDataAfterRead == syntheticHistoryDataBeforeRead, "UT-029 只读隔离不修改历史文件")

let asrPartial = try ASRServerEventParser.parse(Data(#"{"type":"conversation.item.input_audio_transcription.text","text":"今天","stash":"天气"}"#.utf8))
tests.check(asrPartial == .partial("今天天气"), "UT-022 ASR 增量合并稳定文字与暂存文字")
let asrSessionCreated = try ASRServerEventParser.parse(Data(#"{"type":"session.created"}"#.utf8))
tests.check(asrSessionCreated == .sessionCreated, "UT-027 ASR 会话建立事件可识别")
let asrSessionUpdated = try ASRServerEventParser.parse(Data(#"{"type":"session.updated"}"#.utf8))
tests.check(asrSessionUpdated == .sessionUpdated, "UT-027 ASR 会话就绪事件可识别")
let asrCompleted = try ASRServerEventParser.parse(Data(#"{"type":"conversation.item.input_audio_transcription.completed","transcript":"今天天气很好"}"#.utf8))
tests.check(asrCompleted == .completed("今天天气很好"), "UT-022 ASR 完成事件返回本次完整转写")
let asrFinished = try ASRServerEventParser.parse(Data(#"{"type":"session.finished"}"#.utf8))
tests.check(asrFinished == .finished, "UT-022 ASR 会话结束事件可识别")
let asrFailure = try ASRServerEventParser.parse(Data(#"{"type":"error","error":{"message":"鉴权失败"}}"#.utf8))
tests.check(asrFailure == .failed("鉴权失败"), "UT-022 ASR 错误事件返回可行动原因")
tests.check(ASRSessionValidationGate.decision(for: asrSessionCreated) == .waiting, "UT-031 验证收到 session.created 后继续等待")
tests.check(ASRSessionValidationGate.decision(for: asrSessionUpdated) == .succeeded, "UT-031 验证仅在 session.updated 后成功")
tests.check(ASRSessionValidationGate.decision(for: asrFailure) == .failed, "UT-031 验证收到协议错误后失败")
tests.check(ASRSessionValidationGate.decision(for: asrFinished) == .failed, "UT-031 session.updated 前结束会话视为失败")

tests.check(LeadingSpeechFillerSanitizer.sanitize("嗯。") == "", "UT-042 只有开头口头词时清理为空")
tests.check(
    LeadingSpeechFillerSanitizer.sanitize("嗯，呃，今天开会") == "今天开会",
    "UT-042 连续开头口头词与标点被清理"
)
tests.check(
    LeadingSpeechFillerSanitizer.sanitize(" 额……正文 ") == "正文",
    "UT-042 开头空白与省略号被清理"
)
tests.check(
    LeadingSpeechFillerSanitizer.sanitize("嗯哼，我知道了") == "嗯哼，我知道了"
        && LeadingSpeechFillerSanitizer.sanitize("额头有点热") == "额头有点热"
        && LeadingSpeechFillerSanitizer.sanitize("今天嗯了一声") == "今天嗯了一声",
    "UT-042 非独立词与正文内部口头词不误删"
)
let sanitizedTwice = LeadingSpeechFillerSanitizer.sanitize("嗯。今天开会")
tests.check(
    LeadingSpeechFillerSanitizer.sanitize(sanitizedTwice) == sanitizedTwice,
    "UT-042 开头口头词清理保持幂等"
)
tests.check(
    !GrammarInputValidator.validate(LeadingSpeechFillerSanitizer.sanitize("呃……")).isValid,
    "UT-042 清理后为空按无可处理文字处理"
)

let invalidGrammarInput = GrammarInputValidator.validate("  ")
tests.check(!invalidGrammarInput.isValid, "UT-023 拒绝空白 ASR 文本进入改写")
let validGrammarInput = GrammarInputValidator.validate("嗯，我今天去过北京。")
tests.check(validGrammarInput.isValid, "UT-023 接受正常中文 ASR 文本")
let processingRequest = try RewriteRequestBuilder.request(
    baseURL: RewriteModel.qwenPlus.defaultBaseURL,
    model: .qwenPlus,
    apiKey: "rewrite-key",
    rawText: "嗯，我昨天去北京明天回来",
    writingMode: .rewrite,
    grammarValidationEnabled: true,
    dictionaryWords: ["VoiceInput"]
)
let processingBody = String(data: processingRequest.httpBody ?? Data(), encoding: .utf8) ?? ""
tests.check(processingBody.contains("我昨天去北京明天回来"), "UT-023 改写请求使用本次 ASR 文本")
tests.check(
    processingBody.contains("grammar_valid") && processingBody.contains("保留数字、时间、否定"),
    "UT-023 改写请求包含语法校验与语义保护"
)
tests.check(
    processingBody.contains("removed_tokens 和 grammar_issues 必须是字符串数组")
        && processingBody.contains("无内容时返回 []")
        && processingBody.contains("grammar_valid 必须是布尔值"),
    "UT-081 改写请求明确四字段类型和空数组约束"
)
tests.check(
    processingBody.contains("明确编号或步骤用有序列表")
        && processingBody.contains("并列事项用无序列表")
        && processingBody.contains("不同主题分段")
        && processingBody.contains("单一短句保持单段"),
    "UT-043 改写请求包含四类排版规则"
)
tests.check(
    processingBody.contains("仅包含整理后的正文")
        && processingBody.contains("不补充事实")
        && processingBody.contains("保留总领句、事项顺序及从属关系"),
    "UT-043 保留正文、引导句及事项顺序"
)
tests.check(
    processingBody.contains("优先匹配个人词典")
        && processingBody.contains("中文近音、英文拆词或中英混写")
        && processingBody.contains("词典未收录时")
        && processingBody.contains("候选不明确时保留原文")
        && processingBody.contains("将 dictionary_words 作为疑似错词的优先候选")
        && !processingBody.contains("仅用于已确认术语"),
    "UT-081 词典参与术语判断，词典外结合开发语境，保留不明确片段"
)
let processingBodyObject = try JSONSerialization.jsonObject(with: processingRequest.httpBody ?? Data()) as? [String: Any]
let processingResponseFormat = processingBodyObject?["response_format"] as? [String: Any]
tests.check(processingBodyObject?["enable_thinking"] as? Bool == false, "UT-038 正式改写显式关闭千问思考模式")
tests.check(processingBodyObject?["thinking"] == nil, "UT-054 千问正式改写不发送豆包思考字段")
tests.check(processingBodyObject?["temperature"] as? Int == 0, "UT-038 关闭思考后保持确定性温度")
tests.check(processingResponseFormat?["type"] as? String == "json_object", "UT-038 关闭思考后保持 JSON 对象输出")
let doubaoProcessingRequest = try RewriteRequestBuilder.request(
    baseURL: RewriteModel.doubaoSeed20Mini.defaultBaseURL,
    model: .doubaoSeed20Mini,
    apiKey: "doubao-rewrite-key",
    rawText: "请把这句口语整理得更清楚",
    writingMode: .rewrite,
    grammarValidationEnabled: true,
    dictionaryWords: []
)
let doubaoProcessingBody = try JSONSerialization.jsonObject(with: doubaoProcessingRequest.httpBody ?? Data()) as? [String: Any]
let doubaoProcessingThinking = doubaoProcessingBody?["thinking"] as? [String: Any]
tests.check(
    doubaoProcessingThinking?["type"] as? String == "disabled"
        && doubaoProcessingBody?["enable_thinking"] == nil,
    "UT-054 豆包正式改写只发送火山方舟关闭思考字段"
)
tests.check(
    (doubaoProcessingBody?["response_format"] as? [String: Any])?["type"] as? String == "json_object"
        && doubaoProcessingBody?["stream"] as? Bool == false,
    "UT-054 豆包正式改写保持结构化非流式单请求"
)
let processingResponse = Data(#"{"choices":[{"message":{"content":"{\"rewritten_text\":\"我昨天去了北京，明天回来。\",\"removed_tokens\":[\"嗯\"],\"grammar_valid\":false,\"grammar_issues\":[\"缺少助词和标点\"]}"}}]}"#.utf8)
let parsedRewrite = try RewriteRequestBuilder.parseResponse(processingResponse)
tests.check(parsedRewrite.rewrittenText == "我昨天去了北京，明天回来。", "UT-023 解析本次结构化改写正文")
tests.check(parsedRewrite.grammarIssues == ["缺少助词和标点"], "UT-023 解析语法问题")

let fixedDate = Date(timeIntervalSince1970: 1_800_000_000)
let firstDynamicResult = SpeechResultFactory.make(
    rawText: "第一段实时转写",
    rewriteResult: RewriteResult(rewrittenText: "第一段结果", removedTokens: [], grammarValid: true, grammarIssues: []),
    writingMode: .rewrite,
    timestamp: fixedDate
)
let secondDynamicResult = SpeechResultFactory.make(
    rawText: "第二段实时转写",
    rewriteResult: nil,
    writingMode: .rewrite,
    timestamp: fixedDate.addingTimeInterval(1)
)
tests.check(firstDynamicResult.id != secondDynamicResult.id, "UT-024 每次完成生成不同结果 ID")
tests.check(firstDynamicResult.rewrittenText == "第一段结果", "UT-024 使用本次改写响应")
tests.check(secondDynamicResult.rewrittenText == "第二段实时转写", "UT-024 改写失败降级为本次原声")
tests.check(firstDynamicResult.timestamp != secondDynamicResult.timestamp, "UT-024 每次完成保留独立时间")

let preparedFallbackResult = SpeechResultFactory.make(
    rawText: "嗯。今天开会",
    preparedText: "今天开会",
    rewriteResult: nil,
    writingMode: .verbatim,
    timestamp: fixedDate.addingTimeInterval(2)
)
tests.check(
    preparedFallbackResult.rawText == "嗯。今天开会"
        && preparedFallbackResult.rewrittenText == "今天开会",
    "UT-044 历史保留完整原声且原声模式输入清理正文"
)
let preparedRewriteResult = SpeechResultFactory.make(
    rawText: "嗯。第一今天开会第二准备材料",
    preparedText: "第一今天开会第二准备材料",
    rewriteResult: RewriteResult(
        rewrittenText: "1. 今天开会\n2. 准备材料",
        removedTokens: [],
        grammarValid: true,
        grammarIssues: []
    ),
    writingMode: .rewrite,
    timestamp: fixedDate.addingTimeInterval(3)
)
tests.check(
    preparedRewriteResult.rawText == "嗯。第一今天开会第二准备材料"
        && preparedRewriteResult.rewrittenText == "1. 今天开会\n2. 准备材料",
    "UT-044 改写成功使用结构化结果且仍保留完整原声"
)

let leadInSource = "进行以下三点优化。第一点，保持界面一致。第二点，调整字号。第三点，重新设计图标。"
let missingLeadInResult = RewriteResult(
    rewrittenText: "1. 保持界面一致。\n2. 调整字号。\n3. 重新设计图标。",
    removedTokens: ["进行以下三点优化", "嗯"],
    grammarValid: true,
    grammarIssues: []
)
let restoredLeadInResult = RewriteSemanticPreserver.preserve(
    sourceText: leadInSource,
    result: missingLeadInResult
)
tests.check(
    restoredLeadInResult.rewrittenText == "进行以下三点优化：\n\n1. 保持界面一致。\n2. 调整字号。\n3. 重新设计图标。",
    "UT-045 模型遗漏总领句时恢复原文总领句"
)
tests.check(
    restoredLeadInResult.removedTokens == ["嗯"],
    "UT-045 恢复后的总领句不再标记为已删除"
)
let replacedTitleResult = RewriteSemanticPreserver.preserve(
    sourceText: leadInSource,
    result: RewriteResult(
        rewrittenText: "优化建议：\n\n1. 保持界面一致。\n2. 调整字号。\n3. 重新设计图标。",
        removedTokens: [],
        grammarValid: true,
        grammarIssues: []
    )
)
tests.check(
    replacedTitleResult.rewrittenText.hasPrefix("进行以下三点优化：\n\n1. ")
        && !replacedTitleResult.rewrittenText.contains("优化建议"),
    "UT-045 模型自拟标题被原文总领句替换"
)
let inlineNumberedResult = RewriteSemanticPreserver.preserve(
    sourceText: leadInSource,
    result: RewriteResult(
        rewrittenText: "进行以下三点优化：1. 保持界面一致。2. 调整字号。3. 重新设计图标。",
        removedTokens: [],
        grammarValid: true,
        grammarIssues: []
    )
)
tests.check(
    inlineNumberedResult.rewrittenText == "进行以下三点优化：\n\n1. 保持界面一致。\n2. 调整字号。\n3. 重新设计图标。",
    "UT-045 行内编号被规范为保留总领句的多行列表"
)
let unorderedLeadInResult = RewriteSemanticPreserver.preserve(
    sourceText: "有三项并列建议：保留备份，检查指标，不要关闭日志。",
    result: RewriteResult(
        rewrittenText: "- 保留备份\n- 检查指标\n- 不要关闭日志",
        removedTokens: [],
        grammarValid: true,
        grammarIssues: []
    )
)
tests.check(
    unorderedLeadInResult.rewrittenText == "有三项并列建议：\n\n- 保留备份\n- 检查指标\n- 不要关闭日志",
    "UT-045 无序项目列表保留冒号前的原文总领句"
)
let alreadyPreservedResult = RewriteSemanticPreserver.preserve(
    sourceText: leadInSource,
    result: RewriteResult(
        rewrittenText: "进行以下三点优化：\n\n1. 保持界面一致。\n2. 调整字号。\n3. 重新设计图标。",
        removedTokens: [],
        grammarValid: true,
        grammarIssues: []
    )
)
tests.check(
    alreadyPreservedResult.rewrittenText == RewriteSemanticPreserver.preserve(
        sourceText: leadInSource,
        result: alreadyPreservedResult
    ).rewrittenText,
    "UT-045 总领句保护保持幂等且不重复"
)
let ordinaryRewriteResult = RewriteResult(
    rewrittenText: "今天下午三点开会。",
    removedTokens: [],
    grammarValid: true,
    grammarIssues: []
)
tests.check(
    RewriteSemanticPreserver.preserve(sourceText: "今天下午三点开会", result: ordinaryRewriteResult) == ordinaryRewriteResult,
    "UT-045 无明确有序标记的普通文本保持模型结果"
)
let guardedProcessingResponse = Data(#"{"choices":[{"message":{"content":"{\"rewritten_text\":\"1. 保持界面一致。\\n2. 调整字号。\\n3. 重新设计图标。\",\"removed_tokens\":[],\"grammar_valid\":true,\"grammar_issues\":[]}"}}]}"#.utf8)
let parsedGuardedRewrite = try RewriteRequestBuilder.parseResponse(
    guardedProcessingResponse,
    sourceText: leadInSource
)
tests.check(
    parsedGuardedRewrite.rewrittenText.hasPrefix("进行以下三点优化：\n\n1. "),
    "UT-045 生产响应解析路径应用总领句保护"
)
let nestedOrderedText = "检查以下两组内容：\n\n1. 客户端。\n    1. 安装。\n    2. 恢复备份。\n2. 服务端。"
let nestedBulletText = "检查两组内容：\n\n- 客户端\n    - 安装\n        - 确认版本\n    - 恢复备份\n- 服务端"
let mixedListText = "检查以下两组内容：\n\n1. 客户端。\n    - 安装\n    - 恢复备份\n2. 服务端。"
let numericListText = "进行以下两项检查：\n\n1. 核对版本 12.3、排名第 2、批次 2026.10 和数量 3.5；保留分类 2、其他事项。\n2. 2026 年的结果保持不变。"
for (name, sourceText, rewrittenText) in [
    ("有序子项", "检查以下两组内容。第一点，客户端。第二点，服务端。", nestedOrderedText),
    ("多层无序子项", "检查两组内容：客户端和服务端。", nestedBulletText),
    ("混合子项", "检查以下两组内容。第一点，客户端。第二点，服务端。", mixedListText),
    ("正文真实数字", "进行以下两项检查。第一点，核对版本、排名和数量。第二点，保持结果。", numericListText),
] {
    let responseContent = try JSONSerialization.data(withJSONObject: [
        "rewritten_text": rewrittenText,
        "removed_tokens": [String](),
        "grammar_valid": true,
        "grammar_issues": [String](),
    ])
    let response = try JSONSerialization.data(withJSONObject: [
        "choices": [["message": ["content": String(data: responseContent, encoding: .utf8)!]]],
    ])
    let parsed = try RewriteRequestBuilder.parseResponse(response, sourceText: sourceText)
    tests.check(parsed.rewrittenText == rewrittenText, "UT-PROMPT 生产解析保留\(name)的换行、缩进与内容")
    tests.check(
        RewriteSemanticPreserver.preserve(sourceText: sourceText, result: parsed) == parsed,
        "UT-PROMPT \(name)后处理保持幂等"
    )
}
let inlineBulletResult = RewriteSemanticPreserver.preserve(
    sourceText: "检查两组内容：客户端和服务端。",
    result: RewriteResult(
        rewrittenText: "- 客户端。- 服务端。",
        removedTokens: [], grammarValid: true, grammarIssues: []
    )
)
tests.check(
    inlineBulletResult.rewrittenText == "检查两组内容：\n\n- 客户端。\n- 服务端。",
    "UT-PROMPT 明确句末边界的行内项目仍拆为多行"
)
let spacedInlineOrderedResult = RewriteSemanticPreserver.preserve(
    sourceText: "检查以下两项。第一点，检查接口。第二点，补充测试。",
    result: RewriteResult(
        rewrittenText: "1. 检查接口 2. 补充测试",
        removedTokens: [], grammarValid: true, grammarIssues: []
    )
)
tests.check(
    spacedInlineOrderedResult.rewrittenText == "检查以下两项：\n\n1. 检查接口\n2. 补充测试",
    "UT-PROMPT 空格分隔的明确行内编号仍拆为多行"
)
let spacedInlineBulletResult = RewriteSemanticPreserver.preserve(
    sourceText: "检查两项：接口和测试。",
    result: RewriteResult(
        rewrittenText: "- 检查接口 - 补充测试",
        removedTokens: [], grammarValid: true, grammarIssues: []
    )
)
tests.check(
    spacedInlineBulletResult.rewrittenText == "检查两项：\n\n- 检查接口\n- 补充测试",
    "UT-PROMPT 空格分隔的明确行内项目仍拆为多行"
)

var grammarPreferences = ProductPreferences.default
grammarPreferences.grammarValidationEnabled = false
preferenceStore.save(grammarPreferences)
let reloadedGrammarPreferences = preferenceStore.load()
tests.check(!reloadedGrammarPreferences.grammarValidationEnabled, "UT-025 语法校验开关持久化")
tests.check(reloadedGrammarPreferences.writingMode == grammarPreferences.writingMode, "UT-025 语法开关不覆盖输出模式")

let diagnosticRoot = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputCoreTests.diagnostics.\(UUID().uuidString)", isDirectory: true)
let diagnosticURL = diagnosticRoot.appendingPathComponent("voice-input.log")
defer { try? FileManager.default.removeItem(at: diagnosticRoot) }
let diagnosticLog = DiagnosticLog(fileURL: diagnosticURL, maxFileBytes: 256)
diagnosticLog.write(
    .error,
    component: "test",
    event: "request.failed",
    metadata: [
        "api_key": "sk-sensitive-test-key",
        "authorization": "Bearer sk-sensitive-test-key",
        "transcript": "这是不得落盘的测试正文",
        "status": "401",
    ]
)
let diagnosticContents = try String(contentsOf: diagnosticURL, encoding: .utf8)
tests.check(diagnosticContents.contains("request.failed") && diagnosticContents.contains("status=401"), "UT-028 诊断日志保留事件与非敏感状态")
tests.check(!diagnosticContents.contains("sk-sensitive-test-key"), "UT-028 诊断日志不写入 API Key")
tests.check(!diagnosticContents.contains("这是不得落盘的测试正文"), "UT-028 诊断日志不写入转写正文")
let diagnosticFileAttributes = try FileManager.default.attributesOfItem(atPath: diagnosticURL.path)
let diagnosticDirectoryAttributes = try FileManager.default.attributesOfItem(atPath: diagnosticRoot.path)
tests.check((diagnosticFileAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600, "UT-028 诊断日志文件权限为 0600")
tests.check((diagnosticDirectoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700, "UT-028 诊断日志目录权限为 0700")
for index in 0..<12 {
    diagnosticLog.write(.info, component: "test", event: "rotation.\(index)", metadata: ["status": String(index)])
}
tests.check(FileManager.default.fileExists(atPath: diagnosticURL.appendingPathExtension("1").path), "UT-028 诊断日志超限后保留一份轮转文件")

let rotationRoot = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputCoreTests.rotation.\(UUID().uuidString)", isDirectory: true)
let rotationURL = rotationRoot.appendingPathComponent("voice-input.log")
defer { try? FileManager.default.removeItem(at: rotationRoot) }
let rotationLog = DiagnosticLog(fileURL: rotationURL, maxFileBytes: 256, maxArchivedFiles: 4)
for sequence in 0..<80 {
    rotationLog.write(
        .info,
        component: "rotation_test",
        event: "entry",
        metadata: ["sequence": String(sequence), "padding": "abcdefghijklmno"]
    )
}
let retainedRotationURLs = (0...4).map { index in
    index == 0 ? rotationURL : rotationURL.appendingPathExtension(String(index))
}
tests.check(
    retainedRotationURLs.allSatisfy { FileManager.default.fileExists(atPath: $0.path) }
        && !FileManager.default.fileExists(atPath: rotationURL.appendingPathExtension("5").path),
    "UT-068 诊断日志只保留当前文件与四份历史"
)
let retainedRotationContents = try retainedRotationURLs.map { try String(contentsOf: $0, encoding: .utf8) }
let newestSequenceByFile = retainedRotationContents.map { contents -> Int in
    contents
        .split(separator: "\n")
        .compactMap { line in
            line.split(separator: " ").first(where: { $0.hasPrefix("sequence=") })
                .flatMap { Int($0.dropFirst("sequence=".count)) }
        }
        .max() ?? -1
}
tests.check(
    zip(newestSequenceByFile, newestSequenceByFile.dropFirst()).allSatisfy(>),
    "UT-068 轮转文件按当前、.1 到 .4 从新到旧排列"
)
tests.check(
    retainedRotationURLs.allSatisfy { url in
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.posixPermissions] as? NSNumber)?.intValue == 0o600
    },
    "UT-068 当前与全部轮转日志权限均为 0600"
)
tests.check(
    retainedRotationURLs.allSatisfy { url in
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.intValue ?? Int.max <= 256
    },
    "UT-068 当前与全部轮转日志均不超过单文件容量"
)

let metadataError = NSError(domain: "VoiceInputTests.Transport", code: 902, userInfo: nil)
let errorMetadata = DiagnosticErrorMetadata.make(
    error: metadataError,
    category: "transport",
    safeMessage: "连接阶段失败",
    providerCode: "45000081"
)
tests.check(
    errorMetadata["error_category"] == "transport"
        && errorMetadata["error_domain"] == "VoiceInputTests.Transport"
        && errorMetadata["error_code"] == "902"
        && errorMetadata["provider_code"] == "45000081"
        && errorMetadata["error_message"] == "连接阶段失败",
    "UT-069 错误元数据保留稳定分类、域、错误码、服务码与安全说明"
)
let privacyRoot = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputCoreTests.privacy.\(UUID().uuidString)", isDirectory: true)
let privacyURL = privacyRoot.appendingPathComponent("voice-input.log")
defer { try? FileManager.default.removeItem(at: privacyRoot) }
let privacyLog = DiagnosticLog(fileURL: privacyURL, maxFileBytes: 256, maxArchivedFiles: 4)
let fakeJWT = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0In0.signature"
for sequence in 0..<40 {
    privacyLog.write(
        .error,
        component: "privacy_test",
        event: "request.failed",
        metadata: [
            "sequence": String(sequence),
            "error_message": "连接失败 authorization=Bearer secret-token api_key=sk-secret \(fakeJWT)",
            "transcript": "不得落盘的用户正文",
        ]
    )
}
let privacyContents = try (0...4).compactMap { index -> String? in
    let url = index == 0 ? privacyURL : privacyURL.appendingPathExtension(String(index))
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    return try String(contentsOf: url, encoding: .utf8)
}.joined(separator: "\n")
tests.check(
    !privacyContents.contains("secret-token")
        && !privacyContents.contains("sk-secret")
        && !privacyContents.contains(fakeJWT)
        && !privacyContents.contains("不得落盘的用户正文"),
    "UT-069 当前与全部轮转日志都不会泄露密钥、JWT 或正文"
)

let permissionStartedAt = Date(timeIntervalSince1970: 100)
let permissionCheckedAt = Date(timeIntervalSince1970: 101)
var microphoneFeedback = PermissionCheckFeedback.idle
var accessibilityFeedback = PermissionCheckFeedback.idle
microphoneFeedback = .checking(startedAt: permissionStartedAt)
accessibilityFeedback = .denied(checkedAt: permissionCheckedAt, detail: "系统未授权")
tests.check(
    microphoneFeedback.isChecking
        && !accessibilityFeedback.isChecking
        && accessibilityFeedback.checkedAt == permissionCheckedAt,
    "UT-070 麦克风与辅助功能检查状态彼此独立且保留检查时间"
)
microphoneFeedback = .succeeded(checkedAt: permissionCheckedAt, detail: "麦克风可用")
accessibilityFeedback = .failed(checkedAt: permissionCheckedAt, detail: "系统已授权，但 Fn 监听注册失败")
tests.check(
    microphoneFeedback.isSuccessful
        && accessibilityFeedback.isFailure
        && accessibilityFeedback.detail?.contains("监听") == true,
    "UT-070 权限成功与监听失败不会被合并成同一个结果"
)

var selfTest = FunctionKeySelfTestStateMachine()
let selfTestStartedAt = Date(timeIntervalSince1970: 200)
selfTest.start(now: selfTestStartedAt, timeout: 5)
tests.check(
    selfTest.state == .waiting(startedAt: selfTestStartedAt, deadline: selfTestStartedAt.addingTimeInterval(5)),
    "UT-071 Fn 自检进入五秒等待态"
)
tests.check(
    selfTest.handle(.released, now: selfTestStartedAt.addingTimeInterval(1)) == .notConsumed,
    "UT-071 未检测到按下前的 Fn 释放事件不完成自检"
)
tests.check(
    selfTest.handle(.pressed, now: selfTestStartedAt.addingTimeInterval(2)) == .succeeded
        && selfTest.state == .succeeded(detectedAt: selfTestStartedAt.addingTimeInterval(2)),
    "UT-071 Fn 按下被自检消费并进入成功态"
)
tests.check(
    selfTest.handle(.released, now: selfTestStartedAt.addingTimeInterval(2.1)) == .consumed,
    "UT-071 自检成功后的 Fn 释放也被消费"
)
selfTest.start(now: selfTestStartedAt, timeout: 5)
tests.check(
    selfTest.advance(now: selfTestStartedAt.addingTimeInterval(5))
        && selfTest.state == .timedOut(checkedAt: selfTestStartedAt.addingTimeInterval(5)),
    "UT-071 Fn 自检五秒未收到物理按键时明确超时"
)
selfTest.cancel()
tests.check(selfTest.state == .idle, "UT-071 Fn 自检可取消并再次开始")

tests.check(
    FunctionKeyRegistrationPolicy.action(
        isStandaloneFunctionKey: true,
        isAccessibilityAuthorized: false,
        isBusy: false,
        trigger: .userPermissionCheck
    ) == .permissionRequired,
    "UT-072 未授权与监听未注册分别表达"
)
tests.check(
    FunctionKeyRegistrationPolicy.action(
        isStandaloneFunctionKey: true,
        isAccessibilityAuthorized: true,
        isBusy: false,
        trigger: .appActive
    ) == .register,
    "UT-072 应用回到前台且空闲时重建 Fn 监听"
)
tests.check(
    FunctionKeyRegistrationPolicy.action(
        isStandaloneFunctionKey: true,
        isAccessibilityAuthorized: true,
        isBusy: true,
        trigger: .appActive
    ) == .deferred,
    "UT-072 录音或处理中回到前台不会重建监听"
)
tests.check(
    FunctionKeyRegistrationPolicy.action(
        isStandaloneFunctionKey: false,
        isAccessibilityAuthorized: true,
        isBusy: false,
        trigger: .appActive
    ) == .notApplicable,
    "UT-072 组合键不进入 Fn 监听恢复路径"
)
let qaDefaultsSuite = "VoiceInputQA.\(UUID().uuidString)"
defer { UserDefaults.standard.removePersistentDomain(forName: qaDefaultsSuite) }
let isolatedShortcutStore = ShortcutConfigurationStore.forCurrentProcess(
    arguments: ["VoiceInput", "--qa-defaults-suite", qaDefaultsSuite]
)
let isolatedShortcut = ShortcutConfiguration(keyCode: 26, modifiers: [.control, .option], displayName: "Control + Option + 7")
isolatedShortcutStore.save(configuration: isolatedShortcut)
tests.check(isolatedShortcutStore.loadConfiguration() == isolatedShortcut, "UT-025 QA 快捷键使用隔离 UserDefaults suite")
isolatedShortcutStore.save(configuration: .functionKey)
tests.check(isolatedShortcutStore.loadConfiguration() == .functionKey, "UT-026 单独 Fn 快捷键可持久化恢复")

let releaseVersion = ApplicationVersion(infoDictionary: [
    "CFBundleShortVersionString": "0.1.5",
    "CFBundleVersion": "6",
])
tests.check(
    releaseVersion.displayName == "0.1.5",
    "UT-033 完整 Bundle 只展示版本号，不附加构建号或括号"
)
tests.check(
    releaseVersion.accessibilityDescription == "应用版本 0.1.5",
    "UT-033 无障碍描述与可见版本号一致"
)

let shortOnlyVersion = ApplicationVersion(infoDictionary: [
    "CFBundleShortVersionString": "0.1.5",
])
tests.check(
    shortOnlyVersion.displayName == "0.1.5",
    "UT-033 缺少构建号时仍展示短版本"
)

let developmentVersion = ApplicationVersion(infoDictionary: [:])
tests.check(
    developmentVersion.displayName == "开发构建"
        && !developmentVersion.accessibilityDescription.isEmpty,
    "UT-033 缺少 Bundle 版本时使用非空降级文案"
)

func checkRelease(_ current: String?, _ tag: String, status: Int = 200,
                  draft: Bool = false, prerelease: Bool = false) -> ReleaseCheck {
    let data = try! JSONSerialization.data(withJSONObject: [
        "tag_name": tag, "draft": draft, "prerelease": prerelease
    ])
    return ReleaseCheck.evaluate(currentVersion: current, status: status, data: data)
}

tests.check(checkRelease("0.1.87", "v0.1.87") == .current, "UPDATE-01 发布标签与短版本相同")
tests.check(checkRelease("0.1.87", "0.1.87") == .current, "UPDATE-02 接受无前缀标签")
tests.check(checkRelease("0.1.9", "v0.1.10") == .available("0.1.10"), "UPDATE-03 按数字比较补丁版本")
tests.check(checkRelease("0.1.100", "v0.2.0") == .available("0.2.0"), "UPDATE-04 次版本优先")
tests.check(checkRelease("0.99.99", "V1.0.0") == .available("1.0.0"), "UPDATE-05 主版本优先")
tests.check(checkRelease("0.1.100", "v0.1.87") == .ahead, "UPDATE-06 本地领先不提示降级")
tests.check(checkRelease(nil, "v0.1.87") == .invalidVersion, "UPDATE-07 不猜测缺失的本地版本")
tests.check(checkRelease("开发构建", "v0.1.87") == .invalidVersion, "UPDATE-08 本地短版本无效")
for invalid in ["", "v0.1", "v0..1", "v0.1.-1", "v0.1.87-beta", "v0.1.87.1", "v0.1.87/other", "v0.1.9999999999999999999999"] {
    tests.check(checkRelease("0.1.86", invalid) == .invalidVersion, "UPDATE-09 拒绝无效标签 \(invalid)")
}
tests.check(checkRelease("0.1.87", "v0.1.88", draft: true) == .unavailable, "UPDATE-10 忽略草稿")
tests.check(checkRelease("0.1.87", "v0.1.88", prerelease: true) == .unavailable, "UPDATE-11 忽略预发布")
tests.check(checkRelease("0.1.87", "v0.1.87", status: 429) == .rateLimited, "UPDATE-12 请求限流可重试")
for status in [403, 404, 503] {
    tests.check(checkRelease("0.1.87", "v0.1.87", status: status) == .unavailable, "UPDATE-13 HTTP \(status) 不误报最新")
}
tests.check(ReleaseCheck.evaluate(currentVersion: "0.1.87", status: 200, data: Data("{}".utf8)) == .unavailable,
            "UPDATE-14 缺少发布信息时不误报最新")
try testReleaseUpdates(&tests)

let settingsPages = SettingsPage.allCases
tests.check(
    settingsPages.map(\.rawValue) == ["models", "input", "system", "about"],
    "UT-049 一级设置页面稳定标识与顺序"
)
tests.check(
    settingsPages.map(\.title) == ["模型", "录音与输入", "系统", "关于"],
    "UT-049 一级设置页面标题完整"
)
tests.check(
    InputCompletionNavigationPolicy.destination == .currentPage,
    "UT-051 成功输入后保留当前一级页面"
)

let homeModeSuiteName = "VoiceInputCoreTests.home-mode.\(UUID().uuidString)"
let homeModeDefaults = UserDefaults(suiteName: homeModeSuiteName)!
defer { homeModeDefaults.removePersistentDomain(forName: homeModeSuiteName) }
let homeModeStore = ProductPreferencesStore(defaults: homeModeDefaults)
var homeModePreferences = homeModeStore.load()
homeModePreferences.writingMode = .verbatim
homeModeStore.save(homeModePreferences)
tests.check(homeModeStore.load().writingMode == .verbatim, "UT-050 主页原声模式持久化")
homeModePreferences.writingMode = .rewrite
homeModeStore.save(homeModePreferences)
tests.check(homeModeStore.load().writingMode == .rewrite, "UT-050 主页轻量改写模式持久化")

tests.check(
    DailyCharacterCountingPolicy.characterCount(
        for: "你好，AI 👨‍👩‍👧‍👦\n",
        isProductionCompletion: true
    ) == 8,
    "UT-046 最终字符按用户可见字符计数并包含标点空白"
)
tests.check(
    DailyCharacterCountingPolicy.characterCount(for: " \n\t ", isProductionCompletion: true) == nil,
    "UT-046 纯空白最终文本不计数"
)
tests.check(
    DailyCharacterCountingPolicy.characterCount(for: "QA 模拟正文", isProductionCompletion: false) == nil,
    "UT-046 QA 与演示完成不计数"
)

tests.check(
    DailyStatisticsSnapshot.zero.totalCharacters == 0
        && DailyStatisticsSnapshot.zero.averageCharactersPerMinute == nil,
    "UT-STAT 空统计没有速度"
)
let legacyOnlySnapshot = try DailyStatisticsSnapshot.zero.adding(characterCount: 1_280, audioDurationSeconds: nil)
let mixedStatisticsSnapshot = try legacyOnlySnapshot.adding(characterCount: 16, audioDurationSeconds: 8)
tests.check(
    legacyOnlySnapshot.averageCharactersPerMinute == nil
        && mixedStatisticsSnapshot.totalCharacters == 1_296
        && mixedStatisticsSnapshot.timedCharacters == 16
        && mixedStatisticsSnapshot.audioDurationSeconds == 8
        && mixedStatisticsSnapshot.averageCharactersPerMinute == 120,
    "UT-STAT 旧字数不进入新时长的速度分子"
)
let timedStatisticsSnapshot = try DailyStatisticsSnapshot.zero.adding(characterCount: 1_280, audioDurationSeconds: 480)
let weightedStatisticsSnapshot = try timedStatisticsSnapshot.adding(characterCount: 16, audioDurationSeconds: 8)
tests.check(
    weightedStatisticsSnapshot.timedCharacters == 1_296
        && weightedStatisticsSnapshot.audioDurationSeconds == 488
        && weightedStatisticsSnapshot.averageCharactersPerMinute?.rounded() == 159,
    "UT-STAT 速度按总字符与总音频时长加权"
)
for invalidDuration in [0.0, -1.0, Double.nan, Double.infinity, -Double.infinity] {
    let snapshot = try timedStatisticsSnapshot.adding(characterCount: 5, audioDurationSeconds: invalidDuration)
    tests.check(
        snapshot.totalCharacters == 1_285
            && snapshot.timedCharacters == 1_280
            && snapshot.audioDurationSeconds == 480
            && snapshot.averageCharactersPerMinute == 160,
        "UT-STAT 无效时长只累计生成字数"
    )
}
let shortStatisticsSnapshot = try DailyStatisticsSnapshot.zero.adding(characterCount: 1, audioDurationSeconds: 1.0 / 16_000)
tests.check(shortStatisticsSnapshot.averageCharactersPerMinute == 960_000, "UT-STAT 一帧时长保留小数且速度有限")
for invalidCount in [0, -1] {
    do {
        _ = try DailyStatisticsSnapshot.zero.adding(characterCount: invalidCount, audioDurationSeconds: 1)
        tests.check(false, "UT-STAT 非正字符增加量应拒绝")
    } catch {
        tests.check(error as? DailyCharacterStatisticsStoreError == .invalidCharacterCount, "UT-STAT 非正字符增加量错误稳定")
    }
}

var statisticsCalendar = Calendar(identifier: .gregorian)
statisticsCalendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
let statisticsDayOne = statisticsCalendar.date(from: DateComponents(
    year: 2026,
    month: 8,
    day: 13,
    hour: 23,
    minute: 59,
    second: 59
))!
let statisticsDayTwo = statisticsCalendar.date(byAdding: .second, value: 1, to: statisticsDayOne)!
tests.check(
    DailyCharacterDay.key(for: statisticsDayOne, calendar: statisticsCalendar) == "2026-08-13"
        && DailyCharacterDay.key(for: statisticsDayTwo, calendar: statisticsCalendar) == "2026-08-14",
    "UT-047 本地日期键在午夜正确切换"
)

let statisticsRoot = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputCoreTests.daily-statistics.\(UUID().uuidString)", isDirectory: true)
let statisticsURL = statisticsRoot.appendingPathComponent("daily-character-statistics.json")
defer { try? FileManager.default.removeItem(at: statisticsRoot) }
let statisticsStore = LocalDailyCharacterStatisticsStore(fileURL: statisticsURL)
let missingStatisticsTotal = try statisticsStore.total(for: statisticsDayOne, calendar: statisticsCalendar)
tests.check(
    missingStatisticsTotal == 0,
    "API-001 缺少统计文件时当日数量为零"
)
let firstStatisticsTotal = try statisticsStore.record(
    characterCount: 12,
    at: statisticsDayOne,
    calendar: statisticsCalendar
)
let accumulatedStatisticsTotal = try statisticsStore.record(
    characterCount: 8,
    at: statisticsDayOne,
    calendar: statisticsCalendar
)
tests.check(
    firstStatisticsTotal == 12 && accumulatedStatisticsTotal == 20,
    "UT-047 同一自然日原子累计字符数"
)
let nextDayStatisticsTotal = try statisticsStore.record(
    characterCount: 3,
    at: statisticsDayTwo,
    calendar: statisticsCalendar
)
tests.check(
    nextDayStatisticsTotal == 3,
    "UT-047 跨日统计互相隔离"
)
let reloadedStatisticsStore = LocalDailyCharacterStatisticsStore(fileURL: statisticsURL)
let reloadedDayOneTotal = try reloadedStatisticsStore.total(
    for: statisticsDayOne,
    calendar: statisticsCalendar
)
let reloadedDayTwoTotal = try reloadedStatisticsStore.total(
    for: statisticsDayTwo,
    calendar: statisticsCalendar
)
tests.check(
    reloadedDayOneTotal == 20 && reloadedDayTwoTotal == 3,
    "API-001 新 Store 实例从真实 JSON 恢复每日数量"
)
let statisticsFileAttributes = try FileManager.default.attributesOfItem(atPath: statisticsURL.path)
let statisticsDirectoryAttributes = try FileManager.default.attributesOfItem(atPath: statisticsRoot.path)
tests.check(
    (statisticsFileAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600,
    "API-001 统计文件权限为 0600"
)
tests.check(
    (statisticsDirectoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700,
    "API-001 统计目录权限为 0700"
)
let statisticsJSON = try JSONSerialization.jsonObject(with: Data(contentsOf: statisticsURL)) as? [String: Any]
tests.check(
    Set(statisticsJSON?.keys.map { $0 } ?? []) == Set(["version", "dailyTotals", "dailyTimedStatistics"])
        && (statisticsJSON?["version"] as? Int) == 2
        && (statisticsJSON?["dailyTotals"] as? [String: Int]) == ["2026-08-13": 20, "2026-08-14": 3],
    "API-FS v2 JSON 只保存版本、日期和聚合数量及时长"
)

let legacyStatisticsURL = statisticsRoot.appendingPathComponent("legacy-statistics.json")
try Data(#"{"version":1,"dailyTotals":{"2026-08-13":1280}}"#.utf8).write(to: legacyStatisticsURL)
let legacyStatisticsStore = LocalDailyCharacterStatisticsStore(fileURL: legacyStatisticsURL)
let restoredLegacySnapshot = try legacyStatisticsStore.snapshot(for: statisticsDayOne, calendar: statisticsCalendar)
tests.check(restoredLegacySnapshot == legacyOnlySnapshot, "API-FS v1 恢复旧总量但不编造时长")
let upgradedStatisticsSnapshot = try legacyStatisticsStore.record(
    characterCount: 16, audioDurationSeconds: 8, at: statisticsDayOne, calendar: statisticsCalendar
)
let reopenedStatisticsSnapshot = try LocalDailyCharacterStatisticsStore(fileURL: legacyStatisticsURL)
    .snapshot(for: statisticsDayOne, calendar: statisticsCalendar)
tests.check(
    upgradedStatisticsSnapshot == mixedStatisticsSnapshot && reopenedStatisticsSnapshot == mixedStatisticsSnapshot,
    "API-FS v1 写入升级 v2 后重开保留总量与速度"
)
let nextDaySnapshot = try legacyStatisticsStore.snapshot(for: statisticsDayTwo, calendar: statisticsCalendar)
tests.check(nextDaySnapshot == .zero, "UT-STAT 跨日时长与速度互相隔离")
var utcStatisticsCalendar = Calendar(identifier: .gregorian)
utcStatisticsCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
let sameInstantInUTC = try legacyStatisticsStore.snapshot(for: statisticsDayTwo, calendar: utcStatisticsCalendar)
tests.check(sameInstantInUTC == mixedStatisticsSnapshot, "UT-STAT 归日采用调用方本机时区")
let addedWithoutDurationTotal = try legacyStatisticsStore.record(
    characterCount: 4, at: statisticsDayOne, calendar: statisticsCalendar
)
let preservedTimedSnapshot = try legacyStatisticsStore.snapshot(for: statisticsDayOne, calendar: statisticsCalendar)
tests.check(
    addedWithoutDurationTotal == 1_300 && preservedTimedSnapshot.timedCharacters == 16
        && preservedTimedSnapshot.audioDurationSeconds == 8,
    "API-FS 兼容旧 record 接口且保留已有时长聚合"
)
let upgradedStatisticsJSON = try JSONSerialization.jsonObject(with: Data(contentsOf: legacyStatisticsURL)) as? [String: Any]
let savedTimedStatistics = (upgradedStatisticsJSON?["dailyTimedStatistics"] as? [String: [String: Any]])?["2026-08-13"]
tests.check(
    Set(savedTimedStatistics?.keys.map { $0 } ?? []) == Set(["timedCharacters", "audioDurationSeconds"]),
    "API-FS 新字段只保存字符与时长合计，不保存音频或正文"
)

let qaStatisticsURL = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputQA.statistics.\(UUID().uuidString).json")
let qaStatisticsStore = LocalDailyCharacterStatisticsStore.forCurrentProcess(arguments: [
    "VoiceInput", "--qa-statistics-file", qaStatisticsURL.path,
])
tests.check(qaStatisticsStore.fileURL == qaStatisticsURL.standardizedFileURL, "API-001 QA 统计允许隔离临时路径")
let unsafeQAStatisticsStore = LocalDailyCharacterStatisticsStore.forCurrentProcess(arguments: [
    "VoiceInput", "--qa-statistics-file", "/Applications/VoiceInput-statistics.json",
])
tests.check(
    unsafeQAStatisticsStore.fileURL == LocalDailyCharacterStatisticsStore.productionFileURL,
    "API-001 QA 统计拒绝临时目录外路径"
)

let invalidStatisticsRoot = FileManager.default.temporaryDirectory
    .appendingPathComponent("VoiceInputCoreTests.invalid-statistics.\(UUID().uuidString)", isDirectory: true)
try FileManager.default.createDirectory(at: invalidStatisticsRoot, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: invalidStatisticsRoot) }
let unsupportedStatisticsURL = invalidStatisticsRoot.appendingPathComponent("unsupported.json")
try Data(#"{"version":99,"dailyTotals":{"2026-08-13":1}}"#.utf8).write(to: unsupportedStatisticsURL)
do {
    _ = try LocalDailyCharacterStatisticsStore(fileURL: unsupportedStatisticsURL)
        .total(for: statisticsDayOne, calendar: statisticsCalendar)
    tests.check(false, "UT-047 未知统计版本应拒绝读取")
} catch {
    tests.check(
        error as? DailyCharacterStatisticsStoreError == .unsupportedVersion,
        "UT-047 未知统计版本拒绝读取且错误稳定"
    )
}
let negativeStatisticsURL = invalidStatisticsRoot.appendingPathComponent("negative.json")
try Data(#"{"version":1,"dailyTotals":{"2026-08-13":-1}}"#.utf8).write(to: negativeStatisticsURL)
do {
    _ = try LocalDailyCharacterStatisticsStore(fileURL: negativeStatisticsURL)
        .total(for: statisticsDayOne, calendar: statisticsCalendar)
    tests.check(false, "UT-047 负数统计应拒绝读取")
} catch {
    tests.check(
        error as? DailyCharacterStatisticsStoreError == .invalidStoredData,
        "UT-047 负数统计拒绝读取"
    )
}
let overflowStatisticsURL = invalidStatisticsRoot.appendingPathComponent("overflow.json")
try Data("{\"version\":1,\"dailyTotals\":{\"2026-08-13\":\(Int.max)}}".utf8)
    .write(to: overflowStatisticsURL)
do {
    _ = try LocalDailyCharacterStatisticsStore(fileURL: overflowStatisticsURL)
        .record(characterCount: 1, at: statisticsDayOne, calendar: statisticsCalendar)
    tests.check(false, "UT-047 溢出累计应失败")
} catch {
    tests.check(
        error as? DailyCharacterStatisticsStoreError == .overflow,
        "UT-047 累计溢出不会回绕为负数"
    )
}

let invalidTimedStatisticsFixtures = [
    #"{"version":2,"dailyTotals":{"2026-08-13":10},"dailyTimedStatistics":{"2026-08-13":{"timedCharacters":11,"audioDurationSeconds":1}}}"#,
    #"{"version":2,"dailyTotals":{"2026-08-13":10},"dailyTimedStatistics":{"2026-08-13":{"timedCharacters":1,"audioDurationSeconds":-1}}}"#,
    #"{"version":2,"dailyTotals":{"2026-08-13":10},"dailyTimedStatistics":{"2026-08-13":{"timedCharacters":1,"audioDurationSeconds":0}}}"#,
    #"{"version":2,"dailyTotals":{"2026-08-13":10},"dailyTimedStatistics":{"2026-08-13":{"timedCharacters":0,"audioDurationSeconds":1}}}"#,
    #"{"version":2,"dailyTotals":{"2026-08-13":10},"dailyTimedStatistics":{"2026-08-14":{"timedCharacters":1,"audioDurationSeconds":1}}}"#,
    #"{"version":2,"dailyTotals":{"2026-02-30":10},"dailyTimedStatistics":{}}"#,
    #"{"version":2,"dailyTotals":{"2026-08-13":10}}"#,
    #"{"version":2,"dailyTotals":{"2026-08-13":10},"dailyTimedStatistics":{"2026-08-13":{"timedCharacters":1,"audioDurationSeconds":"NaN"}}}"#,
    "not-json",
]
for (index, fixture) in invalidTimedStatisticsFixtures.enumerated() {
    let fixtureURL = invalidStatisticsRoot.appendingPathComponent("invalid-timed-\(index).json")
    let originalData = Data(fixture.utf8)
    try originalData.write(to: fixtureURL)
    do {
        _ = try LocalDailyCharacterStatisticsStore(fileURL: fixtureURL)
            .record(characterCount: 1, audioDurationSeconds: 1, at: statisticsDayOne, calendar: statisticsCalendar)
        tests.check(false, "API-FS 损坏时长或日期不能被覆盖")
    } catch {
        let unchangedData = try Data(contentsOf: fixtureURL)
        tests.check(unchangedData == originalData, "API-FS 拒绝损坏统计并保留原文件 \(index)")
    }
}
let durationOverflowURL = invalidStatisticsRoot.appendingPathComponent("duration-overflow.json")
let durationOverflowStore = LocalDailyCharacterStatisticsStore(fileURL: durationOverflowURL)
_ = try durationOverflowStore.record(characterCount: 1, audioDurationSeconds: Double.greatestFiniteMagnitude,
                                    at: statisticsDayOne, calendar: statisticsCalendar)
let preOverflowData = try Data(contentsOf: durationOverflowURL)
do {
    _ = try durationOverflowStore.record(characterCount: 1, audioDurationSeconds: Double.greatestFiniteMagnitude,
                                        at: statisticsDayOne, calendar: statisticsCalendar)
    tests.check(false, "UT-STAT 时长累计溢出应拒绝")
} catch {
    let unchangedData = try Data(contentsOf: durationOverflowURL)
    tests.check(error as? DailyCharacterStatisticsStoreError == .overflow && unchangedData == preOverflowData,
                "API-FS 时长溢出不会部分写入字符数")
}

tests.check(
    RecordingEscapeCancellationPolicy.shouldCancel(
        isRecording: true,
        keyCode: RecordingEscapeCancellationPolicy.escapeKeyCode,
        isRepeat: false
    ),
    "UT-048 录音态首次 Esc 触发取消"
)
tests.check(
    !RecordingEscapeCancellationPolicy.shouldCancel(
        isRecording: false,
        keyCode: RecordingEscapeCancellationPolicy.escapeKeyCode,
        isRepeat: false
    ),
    "UT-048 非录音态 Esc 不触发取消"
)
tests.check(
    !RecordingEscapeCancellationPolicy.shouldCancel(
        isRecording: true,
        keyCode: 36,
        isRepeat: false
    ),
    "UT-048 录音态其他按键不触发取消"
)
tests.check(
    !RecordingEscapeCancellationPolicy.shouldCancel(
        isRecording: true,
        keyCode: RecordingEscapeCancellationPolicy.escapeKeyCode,
        isRepeat: true
    ),
    "UT-048 Esc 重复事件不重复取消"
)

// Settings prompt persistence and production request contract.
let promptSuite = "VoiceInputQA.SettingsMedium.\(UUID().uuidString)"
let promptDefaults = UserDefaults(suiteName: promptSuite)!
let promptStore = ProductPreferencesStore(defaults: promptDefaults)
tests.check(promptStore.load().rewriteSystemPrompt == nil, "UT-PROMPT 旧偏好默认使用内置提示词")
let customPrompt = "保留原意，结尾使用中文句号。"
var promptPreferences = promptStore.load()
promptPreferences.rewriteSystemPrompt = customPrompt
promptStore.save(promptPreferences)
tests.check(promptStore.load().rewriteSystemPrompt == customPrompt, "UT-PROMPT 自定义提示词保存后可重载")
promptPreferences.rewriteSystemPrompt = RewritePromptConfiguration.defaultText
promptStore.save(promptPreferences)
tests.check(promptStore.load().rewriteSystemPrompt == nil, "UT-PROMPT 重置默认清除覆盖值")
tests.check(RewritePromptConfiguration.normalized("  \n ") == nil, "UT-PROMPT 空白规范化为默认")
func promptRequest(_ prompt: String?, mode: WritingMode = .rewrite, grammarEnabled: Bool = true) throws -> NSDictionary {
    let request = try RewriteRequestBuilder.request(
        baseURL: "https://example.com/v1", model: .qwenPlus, apiKey: "test-key",
        rawText: "明天下午三点开会", writingMode: mode, grammarValidationEnabled: grammarEnabled,
        dictionaryWords: ["VoiceInput"], systemPrompt: prompt
    )
    return try JSONSerialization.jsonObject(with: request.httpBody!) as! NSDictionary
}
let defaultPromptRequest = try promptRequest(nil)
let resetPromptRequest = try promptRequest(RewritePromptConfiguration.defaultText)
tests.check(defaultPromptRequest.isEqual(resetPromptRequest), "UT-PROMPT 默认与重置请求完全一致")
let defaultPromptMessages = defaultPromptRequest["messages"] as! [[String: String]]
let defaultSystemContent = defaultPromptMessages[0]["content"]!
let defaultPromptContent = defaultPromptMessages[1]["content"]!
let defaultPromptData = try JSONSerialization.jsonObject(with: Data(defaultPromptContent.utf8)) as! NSDictionary
tests.check(
    defaultPromptMessages[0]["role"] == "system"
        && defaultSystemContent.hasPrefix(RewritePromptConfiguration.defaultText + "\n\n")
        && defaultSystemContent.components(separatedBy: RewritePromptConfiguration.defaultText).count == 2
        && !defaultPromptContent.contains(RewritePromptConfiguration.introduction),
    "UT-PROMPT 默认规则完整且仅一次进入system角色"
)
tests.check(
    ["【角色】", "【任务】", "【输出格式】", "术语纠正", "开发语境", "轻度整理", "明确改口", "列表每项独占一行"]
        .allSatisfy { RewritePromptConfiguration.defaultText.contains($0) },
    "UT-PROMPT 新默认包含已批准的整理及术语规则"
)
tests.check(
    !defaultPromptContent.contains("{{transcript}}")
        && !defaultSystemContent.contains("{{transcript}}")
        && !RewritePromptConfiguration.defaultText.contains("【待处理转写】")
        && !defaultSystemContent.contains("明天下午三点开会")
        && defaultPromptContent.components(separatedBy: "明天下午三点开会").count == 2
        && defaultPromptData["raw_text"] as? String == "明天下午三点开会",
    "UT-PROMPT 模板不保存占位符且实际输入只注入一次"
)
tests.check(
    defaultSystemContent.contains("rewritten_text 仅包含整理后的正文")
        && defaultSystemContent.components(separatedBy: "只返回 JSON 对象，字段必须是 rewritten_text、removed_tokens、grammar_valid、grammar_issues。").count == 2
        && defaultPromptData.count == 2
        && defaultPromptData["dictionary_words"] as? [String] == ["VoiceInput"],
    "UT-PROMPT 协议仅在system约束且user仅含正文与词典数据"
)
let grammarDisabledRequest = try promptRequest(nil, grammarEnabled: false)
let grammarDisabledMessages = grammarDisabledRequest["messages"] as! [[String: String]]
let grammarDisabledContent = grammarDisabledMessages[0]["content"]!
tests.check(
    grammarDisabledContent.components(separatedBy: "仍执行上述整理与排版规则，但不额外修正语法。").count == 2
        && !grammarDisabledContent.contains("同时修正明显语病")
        && defaultSystemContent.components(separatedBy: "在执行上述整理规则的基础上，同时修正明显语病、缺失助词和标点。").count == 2
        && grammarDisabledMessages[1]["content"] == defaultPromptContent,
    "UT-PROMPT 语法开关只改变system附加约束且保留整理任务"
)
let customPromptRequest = try promptRequest(customPrompt)
let promptMessages = customPromptRequest["messages"] as! [[String: String]]
tests.check(
    promptMessages[0]["role"] == "system"
        && promptMessages[0]["content"] == customPrompt + defaultSystemContent.dropFirst(RewritePromptConfiguration.defaultText.count),
    "UT-PROMPT 自定义指令独立进入system角色且不叠加默认"
)
let dynamicPrompt = promptMessages[1]["content"]!
tests.check(dynamicPrompt == defaultPromptContent, "UT-PROMPT 自定义规则与默认规则使用完全相同的user数据")
tests.check(!dynamicPrompt.contains(RewritePromptConfiguration.introduction), "UT-PROMPT 自定义规则不与默认指令叠加")
let verbatimCustomRequest = try promptRequest(customPrompt, mode: .verbatim)
let verbatimDefaultRequest = try promptRequest(nil, mode: .verbatim)
let verbatimMessages = verbatimDefaultRequest["messages"] as! [[String: String]]
tests.check(
    verbatimCustomRequest.isEqual(verbatimDefaultRequest)
        && verbatimMessages[0]["content"] == "输出合法 JSON，不要使用 Markdown 代码块。"
        && verbatimMessages[1]["content"]!.contains("语法校验：检查并修正明显语病、缺失助词和标点。")
        && verbatimMessages[1]["content"]!.hasSuffix("原始转写：明天下午三点开会"),
    "UT-PROMPT 原声模式保留原消息结构与语法规则且不受自定义提示词影响"
)
promptDefaults.removePersistentDomain(forName: promptSuite)

var microphoneMouseToggle = ShortcutStateMachine()
tests.check(
    microphoneMouseToggle.beginRecording() && microphoneMouseToggle.state == .recording,
    "UT-MIC-RECOVERY 鼠标重试同步快捷键录音状态"
)
tests.check(
    !microphoneMouseToggle.beginRecording() && microphoneMouseToggle.state == .recording,
    "UT-MIC-RECOVERY 重复鼠标启动不再次接受开始请求"
)
tests.check(
    microphoneMouseToggle.handle(.pressed, mode: .toggle) == .stop
        && microphoneMouseToggle.state == .idle,
    "UT-MIC-RECOVERY 鼠标重试后第一次切换快捷键结束录音"
)
tests.check(
    microphoneMouseToggle.handle(.released, mode: .toggle) == .none,
    "UT-MIC-RECOVERY 切换模式停止后的释放不重新启动"
)
tests.check(
    !MicrophoneRecoveryPolicy.canRetry(isErrorActive: false, isShortcutPressed: false, mode: .toggle)
        && !MicrophoneRecoveryPolicy.canRetry(isErrorActive: false, isShortcutPressed: false, mode: .hold),
    "UT-MIC-RECOVERY 错误已结束或取消时不允许重试"
)
tests.check(
    !MicrophoneRecoveryPolicy.canRetry(isErrorActive: true, isShortcutPressed: true, mode: .hold),
    "UT-MIC-RECOVERY 按住模式旧按键未释放时禁止重试"
)
tests.check(
    MicrophoneRecoveryPolicy.canRetry(isErrorActive: true, isShortcutPressed: false, mode: .hold),
    "UT-MIC-RECOVERY 按住模式释放旧按键后允许明确重试"
)
tests.check(
    MicrophoneRecoveryPolicy.canRetry(isErrorActive: true, isShortcutPressed: true, mode: .toggle)
        && MicrophoneRecoveryPolicy.canRetry(isErrorActive: true, isShortcutPressed: false, mode: .toggle),
    "UT-MIC-RECOVERY 切换模式不受按住模式释放门禁影响"
)

var microphoneMouseHold = ShortcutStateMachine()
_ = microphoneMouseHold.handle(.pressed, mode: .hold)
_ = microphoneMouseHold.cancel()
tests.check(
    microphoneMouseHold.handle(.released, mode: .hold) == .none
        && microphoneMouseHold.state == .idle,
    "UT-MIC-RECOVERY 启动失败归零后旧释放不启动或停止会话"
)
tests.check(
    microphoneMouseHold.beginRecording()
        && microphoneMouseHold.handle(.released, mode: .hold) == .none
        && microphoneMouseHold.handle(.released, mode: .hold) == .none
        && microphoneMouseHold.state == .recording,
    "UT-MIC-RECOVERY 鼠标重试忽略新按下之前的迟到或重复释放"
)
tests.check(
    microphoneMouseHold.handle(.pressed, mode: .hold) == .none
        && microphoneMouseHold.state == .recording
        && microphoneMouseHold.handle(.released, mode: .hold) == .stop,
    "UT-MIC-RECOVERY 鼠标重试后的完整按下释放结束按住模式录音"
)
tests.check(
    microphoneMouseHold.beginRecording()
        && microphoneMouseHold.cancel() == .cancel
        && microphoneMouseHold.cancel() == .none
        && microphoneMouseHold.handle(.released, mode: .hold) == .none,
    "UT-MIC-RECOVERY 取消鼠标重试可重复调用且旧释放不产生动作"
)
tests.check(
    microphoneMouseHold.handle(.pressed, mode: .hold) == .start
        && microphoneMouseHold.handle(.released, mode: .hold) == .stop,
    "UT-MIC-RECOVERY 取消鼠标重试后原按住快捷键行为保持不变"
)

var microphoneRepeatedRetry = ShortcutStateMachine()
_ = microphoneRepeatedRetry.beginRecording()
_ = microphoneRepeatedRetry.handle(.pressed, mode: .hold)
tests.check(
    !microphoneRepeatedRetry.beginRecording()
        && microphoneRepeatedRetry.handle(.released, mode: .hold) == .stop,
    "UT-MIC-RECOVERY 重复鼠标启动不重置已按下后的释放动作"
)

// UT-MIC-01: routing uses stable identity and never falls back for a missing selection.
tests.check(MicrophoneRouting.resolve(selectedUID: nil, availableUIDs: ["a", "b"], defaultUID: "b") == "b", "UT-MIC-01 自动跟随系统默认")
tests.check(MicrophoneRouting.resolve(selectedUID: "a", availableUIDs: ["a", "b"], defaultUID: "b") == "a", "UT-MIC-01 手动选择优先")
tests.check(MicrophoneRouting.resolve(selectedUID: "missing", availableUIDs: ["b"], defaultUID: "b") == nil, "UT-MIC-01 失联设备不回退")
tests.check(MicrophoneRouting.resolve(selectedUID: nil, availableUIDs: ["a"], defaultUID: nil) == nil, "UT-MIC-01 无默认设备不猜测")
tests.check(MicrophoneRouting.resolve(selectedUID: nil, availableUIDs: [], defaultUID: "a") == nil, "UT-MIC-01 不使用不可用默认设备")

let microphoneSuite = "VoiceInputQA.Microphone.\(UUID().uuidString)"
let microphoneDefaults = UserDefaults(suiteName: microphoneSuite)!
let microphoneStore = ProductPreferencesStore(defaults: microphoneDefaults)
var microphonePreferences = microphoneStore.load()
tests.check(microphonePreferences.microphoneDeviceUID == nil && microphonePreferences.microphoneDeviceName == nil, "UT-MIC-02 旧偏好默认自动检测")
microphonePreferences.microphoneDeviceUID = "test-stable-uid"
microphonePreferences.microphoneDeviceName = "测试麦克风"
microphoneStore.save(microphonePreferences)
tests.check(microphoneStore.load().microphoneDeviceUID == "test-stable-uid" && microphoneStore.load().microphoneDeviceName == "测试麦克风", "UT-MIC-02 重新读取保留 UID 与显示名")
microphonePreferences.microphoneDeviceUID = nil
microphonePreferences.microphoneDeviceName = nil
microphoneStore.save(microphonePreferences)
tests.check(microphoneStore.load().microphoneDeviceUID == nil && microphoneStore.load().microphoneDeviceName == nil, "UT-MIC-02 切回自动清除旧选择")
microphoneDefaults.removePersistentDomain(forName: microphoneSuite)

var micMeasurement = MicrophoneMeasurement()
tests.check(micMeasurement.outcome == .noAudio, "UT-MIC-03 无数据不等于静音")
micMeasurement.receive(rms: 0)
tests.check(micMeasurement.outcome == .silent && micMeasurement.level == 0, "UT-MIC-03 有静音音频代表设备已送音")
micMeasurement.receive(rms: 0.0001)
tests.check(micMeasurement.outcome == .silent, "UT-MIC-03 背景底噪不报告声音")
micMeasurement.receive(rms: 0.01)
tests.check(micMeasurement.outcome == .sound && micMeasurement.level > 0, "UT-MIC-03 正常信号可见")
micMeasurement.receive(rms: 0)
tests.check(micMeasurement.outcome == .sound && micMeasurement.level == 0, "UT-MIC-03 结束前静音仍保留声音结果")
micMeasurement.receive(rms: .nan)
tests.check(micMeasurement.level.isFinite && micMeasurement.level == 0, "UT-MIC-03 无效音量不污染显示")
micMeasurement.receive(rms: 10)
tests.check(micMeasurement.level == 1, "UT-MIC-03 音量上限为一")


// Configuration transfer uses real temporary files and an isolated legacy preference domain.
func testModelConfigurationTransfer(_ tests: inout TestHarness) throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("VoiceInputCoreTests.config-transfer.\(UUID().uuidString)", isDirectory: true)
    let suite = "VoiceInputQA.ConfigTransfer.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }
    let sourceURL = root.appendingPathComponent("source/model-config.json")
    let source = LocalModelConfigurationStore(fileURL: sourceURL)
    let destination = LocalModelConfigurationStore(fileURL: root.appendingPathComponent("destination/model-config.json"))
    let prompt = "保留中文与 English。\n逐项保留数字：1、2、3。"
    var fixture = LocalModelConfiguration(
        asr: ASRModelConnectionConfiguration(model: .doubaoSeedASRRealtime, baseURL: "wss://asr.example.com/ws", apiKey: "synthetic-asr-key"),
        rewrite: RewriteModelConnectionConfiguration(model: .qwenPlus, baseURL: "https://rewrite.example.com/v1", apiKey: "synthetic-rewrite-key", systemPrompt: prompt)
    )
    try source.save(fixture)
    let exportDirectory = root.appendingPathComponent("exports", isDirectory: true)
    try FileManager.default.createDirectory(at: exportDirectory, withIntermediateDirectories: true)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: exportDirectory.path)
    let exportURL = exportDirectory.appendingPathComponent("model-config.json")
    try source.exportConfiguration(to: exportURL)
    let savedData = try Data(contentsOf: sourceURL)
    let exportedData = try Data(contentsOf: exportURL)
    tests.check(savedData == exportedData, "UT-ROUNDTRIP 导出与本地存储使用相同JSON编码")
    let exportedObject = try JSONSerialization.jsonObject(with: exportedData) as! [String: Any]
    let rewriteObject = exportedObject["rewrite"] as! [String: Any]
    tests.check(rewriteObject["systemPrompt"] as? String == prompt, "UT-ROUNDTRIP 多行中英文提示词完整进入JSON")
    let imported = try destination.importConfiguration(from: exportURL)
    let reopened = try LocalModelConfigurationStore(fileURL: destination.fileURL).load()
    tests.check(imported == fixture && reopened == fixture, "API-FS-01 导入重开恢复模型地址密钥和提示词")
    let exportAttributes = try FileManager.default.attributesOfItem(atPath: exportURL.path)
    let directoryAttributes = try FileManager.default.attributesOfItem(atPath: exportDirectory.path)
    tests.check((exportAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600, "API-FS-04 导出文件权限为0600")
    tests.check((directoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o755, "API-FS-04 导出不改变用户目录权限")

    var legacyObject = exportedObject
    var legacyRewrite = rewriteObject
    legacyRewrite.removeValue(forKey: "systemPrompt")
    legacyObject["rewrite"] = legacyRewrite
    let legacyData = try JSONSerialization.data(withJSONObject: legacyObject, options: [.sortedKeys])
    try legacyData.write(to: sourceURL)
    let legacyLoaded = try source.load()
    tests.check(legacyLoaded.rewrite.systemPrompt == nil && (try? Data(contentsOf: sourceURL)) == legacyData, "UT-MIGRATE load保留缺字段状态且不擅自写盘")
    defaults.set(prompt, forKey: ProductPreferencesStore.rewriteSystemPromptKey)
    let preferences = ProductPreferencesStore(defaults: defaults)
    let migrated = try source.migrateLegacySystemPrompt(preferences.load().rewriteSystemPrompt)
    tests.check(migrated.rewrite.systemPrompt == prompt && (try? source.load()) == migrated, "API-FS-02 旧JSON从独立UserDefaults迁入自定义提示词")
    let migratedData = try Data(contentsOf: sourceURL)
    let repeated = try source.migrateLegacySystemPrompt("另一个旧偏好")
    tests.check(repeated == migrated && (try? Data(contentsOf: sourceURL)) == migratedData, "UT-MIGRATE 已迁移JSON优先且不重复改写")
    fixture.rewrite.systemPrompt = RewritePromptConfiguration.defaultText
    try source.save(fixture)
    let explicitDefault = try source.migrateLegacySystemPrompt(prompt)
    tests.check(explicitDefault.rewrite.systemPrompt == RewritePromptConfiguration.defaultText, "UT-MIGRATE 显式默认词不会被遗留自定义词覆盖")
    let missing = LocalModelConfigurationStore(fileURL: root.appendingPathComponent("missing/model-config.json"))
    let firstRun = try missing.migrateLegacySystemPrompt(nil)
    tests.check(firstRun.rewrite.systemPrompt == RewritePromptConfiguration.defaultText, "UT-MIGRATE 无旧偏好使用完整默认词")
    let decodedLegacy = try source.decodeImport(data: legacyData)
    tests.check(decodedLegacy.rewrite.systemPrompt == RewritePromptConfiguration.defaultText, "UT-MIGRATE 导入旧JSON补默认词而不复用现有偏好")
    _ = try destination.importConfiguration(decodedLegacy)
    tests.check((try? destination.load().rewrite.systemPrompt) == RewritePromptConfiguration.defaultText, "API-FS-02 导入旧文件的默认词持久化")

    fixture.rewrite.systemPrompt = prompt
    _ = try destination.importConfiguration(fixture)
    let protectedData = try Data(contentsOf: destination.fileURL)
    var invalidObjects: [(String, [String: Any])] = []
    var invalid = exportedObject
    invalid["version"] = 999
    invalidObjects.append(("未知版本", invalid))
    invalid = exportedObject
    var invalidRewrite = rewriteObject
    invalidRewrite["model"] = " "
    invalid["rewrite"] = invalidRewrite
    invalidObjects.append(("空模型", invalid))
    invalidRewrite = rewriteObject
    invalidRewrite["systemPrompt"] = " \n "
    invalid["rewrite"] = invalidRewrite
    invalidObjects.append(("空提示词", invalid))
    invalidRewrite = rewriteObject
    invalidRewrite["systemPrompt"] = 42
    invalid["rewrite"] = invalidRewrite
    invalidObjects.append(("提示词类型错误", invalid))
    invalidRewrite = rewriteObject
    invalidRewrite["baseURL"] = "wss://rewrite.example.com/v1"
    invalid["rewrite"] = invalidRewrite
    invalidObjects.append(("改写协议错误", invalid))
    invalid = exportedObject
    var invalidASR = exportedObject["asr"] as! [String: Any]
    invalidASR["baseURL"] = "https://asr.example.com/ws"
    invalid["asr"] = invalidASR
    invalidObjects.append(("ASR协议错误", invalid))
    for (label, object) in invalidObjects {
        let data = try JSONSerialization.data(withJSONObject: object)
        do {
            _ = try destination.importConfiguration(destination.decodeImport(data: data))
            tests.check(false, "UT-INVALID \(label)必须拒绝")
        } catch {
            tests.check((try? Data(contentsOf: destination.fileURL)) == protectedData, "API-FS-03 \(label)拒绝且不覆盖现有文件")
            tests.check(!error.localizedDescription.contains("synthetic") && !error.localizedDescription.contains(prompt), "UT-INVALID \(label)错误不泄露文件正文")
        }
    }
    do {
        _ = try destination.decodeImport(data: Data("not-json synthetic-secret".utf8))
        tests.check(false, "UT-INVALID 非法JSON必须拒绝")
    } catch {
        tests.check((try? Data(contentsOf: destination.fileURL)) == protectedData && !error.localizedDescription.contains("synthetic-secret"), "API-FS-03 非法JSON保留文件且错误不含正文")
    }
    var invalidTyped = fixture
    invalidTyped.asr.baseURL = "https://asr.example.com/ws"
    do {
        _ = try destination.importConfiguration(invalidTyped)
        tests.check(false, "UT-INVALID 已解析配置仍需验证")
    } catch {
        tests.check((try? Data(contentsOf: destination.fileURL)) == protectedData, "UT-INVALID 确认导入时重新验证且拒绝非法配置")
    }
    do {
        try destination.exportConfiguration(to: exportDirectory)
        tests.check(false, "API-FS-04 导出写入目录应失败")
    } catch {
        tests.check((try? Data(contentsOf: destination.fileURL)) == protectedData, "API-FS-04 导出失败不污染当前配置")
    }
    let failedDestination = root.appendingPathComponent("blocked/model-config.json", isDirectory: true)
    try FileManager.default.createDirectory(at: failedDestination, withIntermediateDirectories: true)
    let sentinelURL = failedDestination.appendingPathComponent("existing-data")
    let sentinel = Data("existing synthetic data".utf8)
    try sentinel.write(to: sentinelURL)
    let blocked = LocalModelConfigurationStore(fileURL: failedDestination)
    do {
        _ = try blocked.importConfiguration(fixture)
        tests.check(false, "API-FS-03 无法替换目标时导入应失败")
    } catch {
        let remaining = try FileManager.default.contentsOfDirectory(atPath: failedDestination.deletingLastPathComponent().path)
        tests.check((try? Data(contentsOf: sentinelURL)) == sentinel && remaining == ["model-config.json"], "API-FS-03 真实写失败保留目标并清理私有临时文件")
    }
    let exportRemainder = try FileManager.default.contentsOfDirectory(atPath: root.path)
    tests.check(!exportRemainder.contains(where: { $0.hasPrefix(".voiceinput-config-") }), "API-FS-04 导出失败清理同目录临时文件")
    let malformedData = Data("{invalid-json}".utf8)
    try malformedData.write(to: sourceURL)
    do {
        _ = try source.migrateLegacySystemPrompt(preferences.load().rewriteSystemPrompt)
        tests.check(false, "UT-MIGRATE 损坏JSON不得迁移覆盖")
    } catch {
        tests.check((try? Data(contentsOf: sourceURL)) == malformedData && preferences.load().rewriteSystemPrompt == prompt, "UT-MIGRATE 迁移失败保留原文件和旧偏好")
    }

    let stageSaved = try destination.save(asr: ASRModelConnectionConfiguration(model: .qwen3ASRFlashRealtime, baseURL: "wss://new-asr.example.com/ws", apiKey: "replacement-synthetic-key"))
    tests.check(stageSaved.rewrite.systemPrompt == prompt, "UT-STAGE 保存ASR保留提示词")
    let rewriteStageSaved = try destination.save(rewrite: RewriteModelConnectionConfiguration(model: .qwenFlash, baseURL: "https://new-rewrite.example.com/v1", apiKey: "replacement-synthetic-key"))
    tests.check(rewriteStageSaved.rewrite.systemPrompt == prompt, "UT-STAGE 单独保存改写连接时保留已有提示词")
    let removed = try destination.removeAPIKey(for: .asr)
    tests.check(removed.rewrite.systemPrompt == prompt && removed.asr.apiKey.isEmpty, "UT-STAGE 移除key保留提示词")
    let switched = RewriteModelSwitchPolicy.configuration(selecting: .doubaoSeed20Mini, saved: fixture.rewrite)
    let switchedWithin = RewriteModelSwitchPolicy.configuration(selecting: .qwenFlash, saved: fixture.rewrite)
    tests.check(switched.systemPrompt == prompt && switchedWithin.systemPrompt == prompt, "UT-STAGE 跨提供方和同提供方模型切换保留提示词")
    let request = try RewriteRequestBuilder.request(
        baseURL: imported.rewrite.baseURL, model: imported.rewrite.model, apiKey: imported.rewrite.apiKey,
        rawText: "测试输入", writingMode: .rewrite, grammarValidationEnabled: false, dictionaryWords: [],
        systemPrompt: imported.rewrite.systemPrompt
    )
    let requestObject = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
    let messages = requestObject["messages"] as! [[String: String]]
    tests.check(messages[0]["role"] == "system" && messages[0]["content"]!.hasPrefix(prompt + "\n\n"), "UT-REQUEST 导入JSON提示词进入实际请求构造")
}
try testModelConfigurationTransfer(&tests)

// Welcome completion is a persisted decision, separate from current permission readiness.
func testSetupReadiness(_ tests: inout TestHarness) throws {
    let suite = "VoiceInputQA.Onboarding.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = OnboardingPreferencesStore(defaults: defaults)
    tests.check(!store.resolveInitialCompletion(hasSavedASR: false), "UT-WELCOME-01 全新用户进入欢迎并持久化未完成")
    tests.check(!store.resolveInitialCompletion(hasSavedASR: true), "UT-WELCOME-02 保存或导入ASR后重开仍等待明确完成")
    store.complete(manualPaste: true)
    tests.check(store.resolveInitialCompletion(hasSavedASR: false), "UT-WELCOME-03 完成后配置删除仍保持初始化完成")
    tests.check(store.manualPasteSelected && store.resolveManualPaste(accessibilityAuthorized: false), "UT-WELCOME-04 主动手动粘贴在重开后保留")
    tests.check(!store.resolveManualPaste(accessibilityAuthorized: true) && !store.manualPasteSelected,
                "UT-WELCOME-05 补齐辅助功能授权后恢复自动输入并持久化")
    tests.check(!store.resolveManualPaste(accessibilityAuthorized: false), "UT-WELCOME-06 再次撤销授权不能隐式选择手动粘贴")
    defaults.removePersistentDomain(forName: suite)
    tests.check(store.resolveInitialCompletion(hasSavedASR: true), "UT-WELCOME-07 升级已有ASR配置的用户不重复欢迎")
    tests.check(store.resolveInitialCompletion(hasSavedASR: false), "UT-WELCOME-08 升级标记后删除配置也不重走欢迎")
    var onboardingShortcut = ShortcutStateMachine()
    _ = onboardingShortcut.handle(.pressed, mode: .toggle)
    _ = onboardingShortcut.cancel()
    tests.check(onboardingShortcut.handle(.pressed, mode: .toggle) == .start,
                "UT-WELCOME-09 未完成欢迎拒绝录音并取消后下一次按键仍开始")
    var ready = SetupReadiness(hasSavedASR: true, microphoneAuthorized: true, deviceAvailable: true,
                               accessibilityAuthorized: true, manualPasteSelected: false)
    tests.check(ready.status == .ready && ready.status.tone == .normal && ready.canCompleteAutomatically,
                "UT-READY-01 已保存ASR和权限齐全为灰灯且可初始化")
    ready.deviceAvailable = false
    tests.check(ready.status == .deviceUnavailable && ready.canCompleteAutomatically,
                "UT-READY-02 缺设备阻止实际使用但不阻止初始化")
    ready.accessibilityAuthorized = false
    tests.check(!ready.canCompleteAutomatically && ready.canCompleteManually,
                "UT-READY-03 未授权辅助功能需主动选择手动粘贴")
    ready.deviceAvailable = true
    tests.check(ready.status == .accessibilityMissing && ready.status.tone == .error,
                "UT-READY-04 未主动手动粘贴时辅助功能缺项红灯")
    ready.manualPasteSelected = true
    tests.check(ready.status == .manualPaste && ready.status.tone == .warning,
                "UT-READY-05 主动手动粘贴为橙灯")
    ready.microphoneAuthorized = false
    tests.check(ready.status == .microphoneMissing && !ready.canCompleteManually,
                "UT-READY-06 麦克风未知或拒绝不允许完成")
    ready.hasSavedASR = false
    ready.deviceAvailable = false
    ready.manualPasteSelected = false
    tests.check(ready.issues == [.modelMissing, .microphoneMissing, .deviceUnavailable, .accessibilityMissing],
                "UT-READY-07 缺项按ASR麦克风设备辅助功能排序")
    tests.check(ready.status == .modelMissing && !ready.canCompleteAutomatically && !ready.canCompleteManually,
                "UT-READY-08 空ASR配置红灯且不能完成")
    ready.hasSavedASR = true
    ready.microphoneAuthorized = true
    ready.isCheckingPermissions = true
    tests.check(!ready.canCompleteAutomatically && !ready.canCompleteManually,
                "UT-READY-09 权限检查期间不能完成初始化")
    ready.isCheckingPermissions = false
    ready.isBusy = true
    tests.check(!ready.canCompleteAutomatically && !ready.canCompleteManually,
                "UT-READY-10 输入忙碌期间不能完成初始化")

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("VoiceInputCoreTests.snapshot.\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let configurationStore = LocalModelConfigurationStore(fileURL: root.appendingPathComponent("saved/model-config.json"))
    do {
        _ = try configurationStore.savedConfigurationJSON()
        tests.check(false, "UT-SNAPSHOT-01 未保存文件不能伪造导出默认值")
    } catch {
        tests.check(!FileManager.default.fileExists(atPath: configurationStore.fileURL.path),
                    "UT-SNAPSHOT-01 未保存文件读取失败且不创建文件")
    }
    var saved = LocalModelConfiguration.default
    saved.asr.apiKey = "synthetic-asr-snapshot"
    saved.rewrite.apiKey = "synthetic-rewrite-snapshot"
    saved.rewrite.systemPrompt = "这是合成的已保存提示词。\n只用于快照测试。"
    try configurationStore.save(saved)
    let snapshot = try configurationStore.savedConfigurationJSON()
    var later = saved
    later.rewrite.systemPrompt = "后来保存的合成提示词"
    try configurationStore.save(later)
    let destination = root.appendingPathComponent("snapshot.json")
    try configurationStore.exportJSON(snapshot, to: destination)
    let bytes = try Data(contentsOf: destination)
    tests.check(bytes == Data(snapshot.utf8), "UT-SNAPSHOT-02 文件输出与显示和复制的固定快照字节一致")
    let decodedSnapshot = try configurationStore.decodeImport(data: bytes)
    tests.check(decodedSnapshot.rewrite.systemPrompt == saved.rewrite.systemPrompt,
                "UT-SNAPSHOT-03 导出窗口打开后再次保存不改变该窗口快照")
    let latestSaved = try configurationStore.load()
    tests.check(latestSaved.rewrite.systemPrompt == later.rewrite.systemPrompt,
                "UT-SNAPSHOT-04 导出快照不回写当前生产配置")
    let permissions = try FileManager.default.attributesOfItem(atPath: destination.path)[.posixPermissions] as? NSNumber
    tests.check(permissions?.intValue == 0o600, "UT-SNAPSHOT-05 固定快照文件保持0600权限")
    for legacyModel in [ASRModel.paraformerRealtimeV2, .funASRRealtime] {
        var unsupported = saved
        unsupported.asr.model = legacyModel
        let candidate = try JSONEncoder().encode(unsupported)
        do {
            _ = try configurationStore.importConfiguration(configurationStore.decodeImport(data: candidate))
            tests.check(false, "UT-SNAPSHOT-08 不支持的旧ASR模型必须拒绝")
        } catch {
            let retained = try configurationStore.load()
            tests.check(error as? LocalModelConfigurationError == .unsupportedASRModel && retained == latestSaved,
                        "UT-SNAPSHOT-08 \(legacyModel.rawValue)导入拒绝且原配置保留")
        }
        let legacyStore = LocalModelConfigurationStore(fileURL: root.appendingPathComponent("legacy-\(legacyModel.rawValue).json"))
        try candidate.write(to: legacyStore.fileURL)
        let legacyLoaded = try legacyStore.load()
        tests.check(legacyLoaded.asr.model == legacyModel, "UT-SNAPSHOT-09 \(legacyModel.rawValue)旧本地文件仍可读取迁移")
    }
    let edited = snapshot.replacingOccurrences(of: "synthetic-asr-snapshot", with: "synthetic-edited-key")
    let validated = try configurationStore.decodeImport(data: Data(edited.utf8))
    tests.check(validated.asr.apiKey == "synthetic-edited-key", "UT-SNAPSHOT-06 文件载入后以最新编辑文本解码")
    do {
        try configurationStore.exportJSON("{invalid synthetic-secret}", to: destination)
        tests.check(false, "UT-SNAPSHOT-07 非法快照不可写入")
    } catch {
        tests.check((try? Data(contentsOf: destination)) == bytes && !error.localizedDescription.contains("synthetic-secret"),
                    "UT-SNAPSHOT-07 非法快照保留原文件且错误不泄露正文")
    }
}
try testSetupReadiness(&tests)
try testModelUsage(&tests)
try testUsageHistoryRetention(&tests)
try testManualModels(&tests)
try testCompactWorkbench(&tests)
try testConcurrentStorage(&tests)

print("\n结果：\(tests.passed) 通过，\(tests.failed) 失败")
if tests.failed > 0 { exit(1) }
