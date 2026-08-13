---
change_id: voice-input-mvp
requirements:
  - REQ-001
  - REQ-002
  - REQ-004
  - REQ-009
  - REQ-013
  - REQ-014
  - REQ-015
  - REQ-016
  - REQ-017
  - REQ-018
  - REQ-019
  - REQ-020
  - REQ-021
  - REQ-022
  - REQ-023
  - REQ-024
  - REQ-025
  - REQ-026
  - REQ-027
  - REQ-028
  - REQ-029
  - REQ-030
  - REQ-031
  - REQ-032
  - REQ-033
  - REQ-034
  - REQ-035
  - REQ-036
  - REQ-037
  - REQ-038
  - REQ-039
  - REQ-040
  - REQ-041
  - REQ-042
status: 已批准
updated_at: 2026-08-11
---

# 声流原生 macOS App 技术设计

## 1. 范围与非目标

本设计交付一个可构建、可签名并可直接启动的原生 `VoiceInput.app`，覆盖原型五页功能、双模型连接配置、本地配置文件、真实连接验证、快捷键配置、开机自启、麦克风授权前置检测、实时 ASR、语法校验与保守改写、真实音量声纹和快速启动。辅助功能跨应用文本注入不在本轮新增实现范围内。

## 2. 当前系统与约定

- 当前仓库同时包含 `prototype/` Web 原型和 `mac-app/` Swift Package 原生客户端，没有 Xcode 工程。
- 构建机为 Apple Silicon，只有 Command Line Tools；使用 Swift Package Manager 构建，避免依赖未安装的完整 Xcode。
- 最低系统为 macOS 14，运行时框架使用 `SwiftUI`、`AppKit`、`AVFoundation`、`ServiceManagement` 和 `Carbon.HIToolbox`。
- 不引入第三方运行时、WebView 或 Electron；启动阶段不访问网络，不初始化 `AVAudioEngine`。

## 3. 分层架构

```text
SwiftUI Views
├── HomeView
├── ModesView
├── DictionaryView
├── HistoryView
├── SettingsView
├── RecorderPanel
└── ShortcutCaptureSheet
        ↓ user intents / observable state
ApplicationModel (@MainActor)
├── LocalModelConfigurationStore
├── ModelConnectionValidator
├── ProductPreferencesStore
├── MicrophonePermissionClient
├── LaunchAtLoginClient
├── GlobalHotKeyController
└── AudioRecorder
        ↓
Application Support JSON / URLSession / macOS Frameworks / UserDefaults
```

## 13. 2026-08-06 实时语音处理增量

- `AudioRecorder` 将设备输入转换为单声道 16 kHz PCM16，分别发布 RMS 音量和音频块。
- `RealtimeASRClient` 通过保存的 ASR `Base URL`、模型 ID 和 Bearer Token 建立 WebSocket；发送 `session.update`、`input_audio_buffer.append`、`commit` 与 `session.finish`，解析增量、完成、结束和错误事件。
- `RewriteRequestBuilder` 使用保存的改写阶段配置调用 `/chat/completions`。响应为 JSON：`rewritten_text`、`removed_tokens`、`grammar_valid`、`grammar_issues`；解析失败或服务失败时降级到本次 ASR 原声。
- `SpeechResultFactory` 只接收本次 ASR/改写数据并创建新 `InputHistoryEntry`，删除运行路径中的固定完成对象。
- `ShortcutCaptureNSView` 使用窗口级本地事件监视器；`ApplicationModel` 在 sheet 生命周期内注销/恢复 Carbon 全局快捷键。
- 主场景从 `WindowGroup` 改为单实例 `Window(id: "main")`；录音浮层按 `recorderState != .idle` 条件渲染。

验收门禁：ASR 空结果、协议错误或网络错误不创建历史；改写错误必须使用本次原声；取消必须停止录音、WebSocket 和处理任务；API Key 不进入日志、历史或可访问性文本。

## 14. 2026-08-07 Qwen3 实时协议与诊断契约

- `ModelValidationRequestBuilder.asrRequest` 是 Qwen3 实时 ASR 的单一请求构造边界：终点必须为 `/api-ws/v1/realtime?model=<model-id>`，握手必须同时带 `Authorization: Bearer ...` 和 `OpenAI-Beta: realtime=v1`。已保存的 `/api-ws/v1/inference` 仅在模型为 `qwen3-asr-flash-realtime` 时可定向迁移为 `/realtime`，不对其他任意路径做猜测。
- `RealtimeASRClient` 在收到 `session.updated` 前只缓冲 PCM 块；确认后才按采集顺序发送 `input_audio_buffer.append`。客户端使用 Manual 断句，用户结束时依次排队 `input_audio_buffer.commit` 和 `session.finish`，必须等待 `session.finished` 才返回原声转写。
- 发送队列保证 `session.update → audio append* → commit → session.finish` 有序；任一终止错误只完成一次 continuation，取消会关闭音频、WebSocket 和改写任务。
- `DiagnosticLog` 使用专用串行队列写入 `~/Library/Logs/VoiceInput/voice-input.log`，目录/文件权限分别为 `0700/0600`；达到 1 MiB 时保留一份 `.1` 轮转文件。日志字段只允许阶段、事件、会话 ID、模型 ID、脱敏 host/path、块数/字节数、耗时、HTTP 状态和错误类别；字段名命中包含 `key`、`token`、`authorization`、`audio`、`text`或 `transcript` 的值强制替换为 `<redacted>`。
- 改写仍仅在 `RealtimeASRClient.finish()` 成功返回后发起；HTTP 失败写入状态码/错误类别并降级本次原声，不写响应正文。

- `ApplicationModel` 是唯一 UI 状态拥有者，所有系统回调回到主线程。
- `LocalModelConfigurationStore` 原子持久化 ASR 与改写模型、URL 和 API Key，保存一个阶段不得覆盖另一阶段；生产路径固定为 `~/Library/Application Support/VoiceInput/model-config.json`。
- `ModelConnectionValidator` 对 ASR 执行带 Bearer Token 的 WebSocket 握手，对改写模型执行最小 `chat/completions` 请求；验证结果只保留在内存。
- `MicrophonePermissionClient` 只读取和请求麦克风状态，不在初始化时弹框。
- `LaunchAtLoginClient` 直接读取 `SMAppService.mainApp.status`，开关不缓存伪状态。
- `GlobalHotKeyController` 使用 Carbon 注册组合键，按下与释放事件分别驱动“按住说话”或“按键切换”。
- `AudioRecorder` 在用户开始录音时才创建 `AVAudioEngine`，只计算音量并完成录音链路验证，不持久化音频。
- `ProductPreferencesStore` 持久化输出模式、词典和完整历史开关；不保存输入正文。
- `LocalInputHistoryStore` 持久化已开启完整历史后的成功结果；`ApplicationModel` 先提交结果对象再更新历史页，固定演示数据不得进入自动完成路径。
- `AudioLevelNormalizer` 将 RMS 转换为感知音量；`WaveformBuffer` 保存固定长度时间序列，UI 不直接处理原始音频。

## 4. 协议契约

本轮新增模型验证网络调用，其余操作仍为单进程方法调用。适用契约如下。

| 操作 | 输入 | 输出 | 超时/重试 | 取消 | 错误 |
| --- | --- | --- | --- | --- | --- |
| `loadModelConfiguration()` | 无 | 完整双阶段配置 | 同步读取 JSON；不重试 | 不适用 | 文件缺失回退默认；损坏文件报告错误且不覆盖 |
| `saveModelConfiguration(_:)` | 两阶段模型、URL、API Key | 保存后的配置 | 原子写入 | 不适用 | 校验或写入失败不覆盖旧文件 |
| `validateConnection(.asr)` | ASR URL、模型 ID、API Key | 握手成功/脱敏错误 | 10 秒超时；用户可重试 | 新验证取消同阶段旧任务 | 401/403、超时、DNS/TLS 错误映射为可行动文案 |
| `validateConnection(.rewrite)` | 改写 URL、模型 ID、API Key | HTTP 2xx/脱敏错误 | 15 秒超时；用户可重试 | 新验证取消同阶段旧任务 | 401/403、429、5xx 和网络错误分别反馈 |
| `refreshMicrophonePermission()` | 无 | `MicrophonePermissionState` | 每次启动和录音前调用 | 不适用 | 未知值按受限制处理 |
| `requestMicrophonePermission()` | 用户主动操作 | 授权后的状态 | 等待系统回调 | 用户关闭系统弹框 | 拒绝后保持禁用并提供设置入口 |
| `setLaunchAtLogin(_:)` | `Bool` | `LaunchAtLoginState` | 单次注册/注销；用户可重试 | 不适用 | 错误不吞掉，开关回滚到真实状态 |
| `registerShortcut(_:)` | `ShortcutConfiguration` | 注册结果 | 保存后立即重注册 | 新注册前注销旧注册 | 冲突时保留旧快捷键并提示 |
| `startRecording()` | 已授权状态 | `recording` 与音量流 | 音频引擎即时启动 | `Esc` 或快捷键结束 | 权限缺失或设备错误不得进入录音态 |
| `loadProductPreferences()` | 无 | 模式、词典、历史开关 | 同步本地读取 | 不适用 | 损坏值回退安全默认值 |
| `removeCredential(stage:)` | 阶段 | 对应 API Key 为空 | 原子更新 JSON | 不适用 | 不影响另一阶段；写入失败保留原文件 |
| `appendAudioLevel(_:)` | `0...1` 感知音量 | 固定长度声纹数组 | 主线程即时更新 | 录音结束清空 | 非有限值按 0 处理 |

## 5. 数据契约

`UserDefaults` 只保存非模型偏好，使用以下稳定键：

| 键 | 类型 | 默认值 | 约束 |
| --- | --- | --- | --- |
| `shortcut.configuration` | JSON `Data` | `Control + Shift + Space` | 必须包含非修饰键 |
| `shortcut.mode` | `String` | `hold` | 仅 `hold` / `toggle` |
| `writing.mode` | `String` | `rewrite` | 仅 `rewrite` / `verbatim` |
| `dictionary.words` | `[String]` | `AutoGLM`、`Typeless`、`Superwhisper` | 去空格、区分大小写去重、按添加顺序保存 |
| `history.enabled` | `Bool` | `false` | 仅控制后续持久化策略 |

开机自启不写入 `UserDefaults`，以 `SMAppService.mainApp.status` 为唯一事实来源。麦克风权限不持久化，由 TCC 系统状态决定。

模型配置不写入 `UserDefaults` 或 Keychain。JSON 合同如下：

| 字段 | 类型 | 约束 |
| --- | --- | --- |
| `version` | `Int` | 当前固定为 `1` |
| `asr.model` / `rewrite.model` | `String` | 必须属于当前可选模型列表 |
| `asr.baseURL` / `rewrite.baseURL` | `String` | `https` 或 `wss` 绝对 URL |
| `asr.apiKey` / `rewrite.apiKey` | `String` | 去除首尾空白后非空；不得写日志或错误文案 |

生产文件为 `~/Library/Application Support/VoiceInput/model-config.json`，父目录权限 `0700`，文件权限 `0600`，使用临时文件加原子替换避免半写入。App 支持仅面向验收的 `--qa-model-config <临时 JSON 路径>`；只接受系统临时目录内路径，不读取或修改生产配置。保存顺序为：校验全部字段 → 编码完整 JSON → 原子替换 → 重读确认。任何失败都保留旧文件。

验证规则：ASR `wss` 地址自动补充 `model=<模型 ID>` 查询参数，并在 WebSocket 握手头使用 `Authorization: Bearer <API Key>`；改写地址在末尾追加 `/chat/completions`，发送 `max_tokens=1`、`stream=false` 的最小请求。响应体不持久化，错误只保留 HTTP 状态或系统错误类别，绝不拼接请求头与 API Key。

## 6. 核心流程

### 6.1 输入完成写入历史

```mermaid
sequenceDiagram
    actor U as 用户
    participant REC as 录音与处理流程
    participant VM as ApplicationModel
    participant MEM as 会话历史
    participant FILE as input-history.json
    participant UI as 历史页

    U->>REC: 结束一次输入
    REC-->>VM: 原声、最终文本、清理词、完成时间
    alt 结果非空
        VM->>MEM: 新记录置顶并设为当前项
        alt 完整本地历史开启
            VM->>FILE: 原子保存倒序记录
            alt 保存成功
                FILE-->>VM: 已持久化
                VM-->>UI: 显示本次结果与已保存状态
            else 保存失败
                FILE-->>VM: 错误
                VM-->>UI: 保留会话结果并提示可重试
            end
        else 完整本地历史关闭
            VM-->>UI: 显示仅本次会话
            VM->>MEM: 5 分钟后删除最新结果
        end
    else 取消、失败或空结果
        VM-->>UI: 保持原历史不变并显示失败反馈
    end
```

```mermaid
sequenceDiagram
    actor U as 用户
    participant UI as SwiftUI
    participant VM as ApplicationModel
    participant MIC as 麦克风权限
    participant AUDIO as AudioRecorder
    participant HOTKEY as 全局快捷键

    U->>HOTKEY: 按下已配置快捷键
    HOTKEY->>VM: handleShortcutPressed()
    VM->>MIC: refresh()
    alt 已授权
        MIC-->>VM: authorized
        VM->>AUDIO: start()
        AUDIO-->>VM: recording + level
        VM-->>UI: 显示正在听
        U->>HOTKEY: 松开或再次按下
        HOTKEY->>VM: finishRecording()
        VM->>AUDIO: stop()
        AUDIO-->>VM: stopped
        VM-->>UI: 显示完成并回待命
    else 未决定
        MIC-->>VM: notDetermined
        VM-->>UI: 禁用录音并显示授权麦克风
        U->>UI: 点击授权麦克风
        UI->>MIC: requestAccess()
        MIC-->>VM: 最新状态
    else 已拒绝或受限制
        MIC-->>VM: denied/restricted
        VM-->>UI: 显示打开系统设置
    end
```

```mermaid
sequenceDiagram
    actor U as 用户
    participant UI as 设置页
    participant VM as ApplicationModel
    participant VAL as 配置校验器
    participant FILE as 本地 JSON 配置
    participant ASR as ASR WebSocket
    participant LLM as 改写 HTTP

    U->>UI: 填写两阶段 Base URL 与新 API Key
    UI->>VM: saveModelConfiguration()
    VM->>VAL: 校验 URL 与凭证完整性
    alt 校验通过
        VAL-->>VM: valid
        VM->>FILE: 原子写入完整双阶段配置
        FILE-->>VM: 写入并重读成功
        VM-->>UI: 显示已保存到本地配置
        U->>UI: 点击 ASR 验证连接
        UI->>VM: validateConnection(.asr)
        VM->>ASR: Bearer WebSocket 握手
        alt 握手成功
            ASR-->>VM: 101 Switching Protocols
            VM-->>UI: ASR 连接可用
        else 鉴权/网络失败
            ASR-->>VM: 脱敏错误
            VM-->>UI: ASR 可行动失败原因
        end
        U->>UI: 点击改写验证连接
        UI->>VM: validateConnection(.rewrite)
        VM->>LLM: 最小 chat/completions
        alt HTTP 2xx
            LLM-->>VM: success
            VM-->>UI: 改写连接可用
        else 鉴权/限流/服务失败
            LLM-->>VM: 脱敏错误
            VM-->>UI: 改写可行动失败原因
        end
    else URL 或密钥缺失
        VAL-->>VM: 字段级错误
        VM-->>UI: 阻止保存并聚焦首个错误
    end
```

```mermaid
sequenceDiagram
    participant MIC as AVAudioEngine
    participant N as AudioLevelNormalizer
    participant VM as ApplicationModel
    participant B as WaveformBuffer
    participant UI as LiveWaveform

    MIC->>N: RMS 样本
    N-->>VM: 0...1 感知音量
    VM->>B: append(level)
    B-->>VM: 固定长度时间序列
    VM-->>UI: 发布各时间点柱高
    alt 停止/取消/权限撤销
        VM->>B: reset()
        B-->>UI: 清空声纹
    end
```

```mermaid
sequenceDiagram
    actor U as 用户
    participant UI as 设置页
    participant VM as ApplicationModel
    participant SM as SMAppService
    participant SYS as 系统登录项设置

    U->>UI: 切换开机时自动启动
    UI->>VM: setLaunchAtLogin(enabled)
    VM->>SM: register()/unregister()
    VM->>SM: 读取真实 status
    alt 注册成功
        SM-->>VM: enabled/notRegistered
        VM-->>UI: 显示已开启/已关闭
    else 需要系统确认
        SM-->>VM: requiresApproval
        VM-->>UI: 显示需要确认
        U->>UI: 打开登录项设置
        UI->>SYS: 打开对应设置页
    else 注册失败
        SM-->>VM: error
        VM-->>UI: 回滚开关并显示错误
    end
```

## 7. 变更点

- 创建 `mac-app/Package.swift` 与原生 Swift 源码。
- 创建 `mac-app/Resources/Info.plist`，声明 `NSMicrophoneUsageDescription`、最低系统与应用标识。
- 创建 `mac-app/scripts/build-app.sh`，默认产出并临时签名 `mac-app/dist/VoiceInput.app`；可通过 `VOICEINPUT_SIGNING_IDENTITY` 指定已有签名身份。
- 创建 `mac-app/Tests/VoiceInputCoreTests`，覆盖配置、权限门禁和快捷键状态机。
- 创建 `ProductPreferences.swift`、`ModelEndpointConfiguration.swift` 与 `LocalModelConfigurationStore.swift`，覆盖原型状态持久化、URL 校验和本地 JSON 边界；删除 `CredentialStore.swift` 与 Security.framework 依赖。
- 创建 `InputHistory.swift`，提供可编码结果模型、倒序追加、撤销和权限收紧的本地历史文件存储。
- 创建 `ModelConnectionValidator.swift`，实现 ASR WebSocket 鉴权握手和改写模型最小 HTTP 验证。
- 创建 `ModesView.swift`、`DictionaryView.swift`、`HistoryView.swift` 与 `LiveWaveform.swift`，把原型五页和动态声纹还原到原生 App。
- 修改 `ApplicationModel`、`ContentView`、`SettingsView`、`RecorderPanel` 与 `AudioRecorder`，接入新状态和系统边界。
- 修改本变更的 `prd.md`、`interaction.md`、`test.md` 和 `task.md`。

## 8. 方案权衡

选择原生 SwiftUI 而不是 Electron：优点是包体小、启动快、系统权限和登录项 API 直接可用；代价是 Web 原型不能直接复用组件代码。选择 Swift Package 而不是 `.xcodeproj`：可在当前只有 Command Line Tools 的机器上构建；未来进入 App Store 时需要再生成正式 Xcode 工程、沙盒能力、应用标识与分发签名。按用户要求选择权限收紧的本地 JSON 而不是 Keychain：优点是配置透明、可迁移且不会触发系统授权弹窗；代价是 API Key 以明文存在于当前用户可读文件中，安全边界依赖 macOS 账户与 `0600` 文件权限，设置页必须明确提示这一点。

## 9. 验证计划

- `swift run -c release VoiceInputCoreTests`：验证模型配置文件、权限、请求构造、配置独立性、麦克风门禁和快捷键状态机。
- `scripts/build-app.sh`：验证 Release 构建、包结构、Info.plist 和临时签名。
- 启动性能脚本：三次测量进程出现耗时、包体大小。
- Computer Use：真实启动 App，验收本地配置保存、模型验证反馈、录音浮层对齐、开机自启真实状态、麦克风未授权提醒、快捷键设置和窗口可交互性。

## 10. 批准

| 项目 | 状态 |
| --- | --- |
| 文档状态 | 已批准 |
| 评审人 | 用户 |
| 批准日期 | 2026-08-04 |
| 当前阻塞 | 无 |

## 15. 2026-08-09 发布身份、历史隔离与图标资源契约

- `Info.plist` 使用 `LSMultipleInstancesProhibited=true` 将 Bundle ID 作为跨路径单实例边界；`Window(id: "main")` 继续保证单进程内单窗口。`VoiceInputApp` 的内容出现回调只刷新系统状态，不主动调用 `NSApp.activate`，菜单栏显式打开操作仍激活既有窗口。
- `LegacySyntheticHistoryPolicy.visibleEntries(_:)` 只在 UI 加载边界过滤已知旧版固定验收正文。`LocalInputHistoryStore.load()` 和磁盘 JSON 保持原样，避免只读启动删除用户数据；新完成结果仍由 `SpeechResultFactory` 从本次 ASR/改写参数生成。
- QA 自动完成必须同时满足显式 QA 参数和隔离临时历史路径，避免生产启动参数误触发固定输入。真实生产历史路径不得接受自动完成夹具。
- 图标源文件为 `Resources/VoiceInputIcon.svg`，机械生成 `VoiceInputIcon.png` 与标准尺寸 `VoiceInput.icns`。`build-app.sh` 将 `.icns` 复制到 `Contents/Resources`，`Info.plist` 通过 `CFBundleIconFile` 引用；发布验证检查 plist、资源、尺寸、签名和包体。
- `CFBundleShortVersionString` 提升为 `0.1.1`、`CFBundleVersion` 提升为 `2`，安装后以二进制 SHA-256 和版本字段双重确认 `/Applications` 与 `dist` 一致。

```mermaid
sequenceDiagram
    actor U as 用户
    participant LS as LaunchServices
    participant APP as VoiceInputApp
    participant STORE as LocalInputHistoryStore
    participant POLICY as LegacySyntheticHistoryPolicy
    participant PIPE as ASR 与改写链路
    participant UI as SwiftUI
    U->>LS: 打开任一路径下的 VoiceInput.app
    alt 已有实例
        LS-->>APP: 拒绝第二实例并激活既有实例
    else 首次启动
        LS->>APP: 启动 Bundle 版本 0.1.1 (2)
        APP->>STORE: 只读 load()
        STORE-->>APP: 原始持久化记录
        APP->>POLICY: visibleEntries(records)
        POLICY-->>UI: 真实记录或空状态
        U->>PIPE: 完成语音输入
        PIPE-->>UI: 本次动态 ASR/改写结果
    end
```

## 16. 2026-08-09 Qwen-ASR Text Frame 与协议验证契约

- `QwenRealtimeASRMessageBuilder` 输出 UTF-8 JSON `String`；`RealtimeASRClient` 的待发送队列只保存 `String`，并统一调用 `URLSessionWebSocketTask.send(.string(...))`。音频仍先编码为 Base64 后放入 JSON，不直接发送 WebSocket Binary Frame。
- `session.update` 收敛为 Qwen-ASR 官方字段：`input_audio_format=pcm`、`sample_rate=16000`、`input_audio_transcription.language=zh` 与 `turn_detection=null`；不发送只属于服务端会话描述的 `modalities`。
- `WebSocketHandshakeProbe` 更名或提升为会话探针：`didOpen` 后发送最小 Text Frame `session.update`，持续接收并忽略 `session.created`，仅以 `session.updated` 作为成功；`error`、关闭、超时与解析失败均返回失败。
- `RealtimeASRClient` 记录 `didCloseWith` 的 Close Code 和是否存在 reason，但不记录 reason 正文。错误分类同时识别 `NSURLErrorDomain` 与 `NSPOSIXErrorDomain` 数字码；POSIX `ENOTCONN(57)` 对用户映射为可行动的 ASR 断开提示。
- 新增可重复脚本 `scripts/verify-asr-realtime-protocol.swift`：从显式配置文件读取现有凭证，只向同一 ASR 端点发送 `session.update` 与 `session.finish`，输出事件类型、Close Code、耗时和退出状态，不输出 API Key、音频或正文。
- 发布版本提升为 `0.1.2 (3)`，以区分包含 Text Frame 修复的新包。

```mermaid
sequenceDiagram
    participant UI as 设置页或录音入口
    participant C as RealtimeASRClient
    participant ASR as Qwen-ASR Realtime
    UI->>C: 验证或开始录音
    C->>ASR: WebSocket Upgrade
    ASR-->>C: session.created
    C->>ASR: Text Frame session.update
    alt 会话配置有效
        ASR-->>C: session.updated
        C-->>UI: 连接可用或开始发送音频
    else 服务拒绝或连接关闭
        ASR-->>C: error / close
        C-->>UI: 可行动失败提示
        C->>C: 记录脱敏错误码与 Close Code
    end
```

## 17. 2026-08-09 跨应用写入与 Fn 快捷键技术契约

### 17.1 范围与非目标

本增量实现 `REQ-002`、`REQ-004`、`REQ-009`、`REQ-034` 与 `REQ-035`：声流在后台响应普通 Carbon 全局组合键或单独 Fn，在录音开始时捕获外部输入目标，处理完成后写回目标并在失败时降级到剪贴板。旧版“辅助功能跨应用文本注入不在本轮新增实现范围内”的描述只适用于 2026-08-04 原生壳交付，本增量取代该限制。

本轮不读取目标文本正文，不实现上下文感知，不覆盖 Secure Input，不支持单独 `Control`、`Option`、`Shift` 或 `Command`，也不伪造物理 Fn 的自动化验收。

### 17.2 分层与系统边界

- `GlobalHotKeyController`：普通组合键继续使用 Carbon `RegisterEventHotKey`；单独 Fn 使用本地与全局 `NSEvent.flagsChanged` 监听，并对重复按下/释放去重。
- `CrossApplicationTextInputClient`：只拥有辅助功能授权查询、开始时目标捕获、结束时 AX 写入、定向粘贴与剪贴板降级；不拥有 ASR、历史或 UI 状态。
- `ApplicationModel`：在麦克风启动前保存一次 `CapturedTextInputTarget`；成功结果生成后选择实际最终文本，调用写入客户端，再根据结果更新浮层、Toast 与历史。取消、ASR 失败或空结果清除目标引用且不写入。
- `SettingsView`：展示 `AXIsProcessTrusted()` 的真实状态和授权/重新检查入口；权限变化后重新注册当前 Fn 快捷键。

### 17.3 操作与数据契约

| 操作 | 输入 | 输出 | 顺序与幂等 | 失败与降级 |
| --- | --- | --- | --- | --- |
| `captureTarget()` | 当前前台应用与系统焦点 | `CapturedTextInputTarget` / `secureField` / `unavailable` | 每次录音只捕获一次；不读取 `AXValue` 或正文 | 安全字段阻止录音；无授权或无焦点记录为不可用，不启动隐式授权弹框 |
| `insert(text:into:)` | 非空最终文本、一次目标快照 | `inserted` / `pasted` / `copiedToClipboard` | 每次成功结果只调用一次；先 AX `kAXSelectedTextAttribute`，再定向粘贴 | AX 写入失败但应用仍在时，激活原应用并发送 `Command+V`；目标失效或无权限时只复制并提示 |
| `registerShortcut(_:)` | Fn 或普通有效组合 | 注册成功或可行动错误 | 新注册前注销旧监听；保存失败恢复旧快捷键 | Fn 未授权时返回 `accessibilityPermissionRequired`；普通 Carbon 冲突保留旧配置 |

`CapturedTextInputTarget` 只保存目标 `pid`、可选 `AXUIElement` 与是否为声流自身，不持久化、不写日志，录音结束、取消或失败后释放。`CrossApplicationTextInsertionOutcome` 是稳定结果枚举：`inserted` 和 `pasted` 表示已尝试完成外部写入，`copiedToClipboard` 表示用户必须手动粘贴。正文只进入目标应用、系统剪贴板和既有历史策略，不进入诊断日志。

### 17.4 核心流程

```mermaid
sequenceDiagram
    actor U as 用户
    participant APP as 外部 IM 或文档
    participant HK as GlobalHotKeyController
    participant VM as ApplicationModel
    participant AX as macOS Accessibility
    participant PIPE as ASR 与改写
    participant PB as 系统剪贴板
    U->>APP: 聚焦可编辑文本框
    U->>HK: 按下 Fn 或全局组合键
    HK->>VM: pressed
    VM->>AX: 捕获前台应用与焦点元素
    alt 安全输入框
        AX-->>VM: secureField
        VM-->>U: 阻止录音并提示不支持
    else 普通目标或暂不可捕获
        VM->>PIPE: 开始录音与实时 ASR
        U->>HK: 松开 Fn 或再次触发
        HK->>VM: released/pressed
        VM->>PIPE: 完成 ASR 后串行改写
        PIPE-->>VM: 本次最终文本
        alt AX 目标仍有效且可写
            VM->>AX: 设置 kAXSelectedTextAttribute
            AX-->>APP: 插入到原光标位置
            VM-->>U: 已输入
        else AX 直写失败但目标应用仍存在
            VM->>PB: 写入最终文本
            VM->>APP: 激活原应用并发送 Command+V
            VM-->>U: 已粘贴到原应用
        else 目标失效或权限不可用
            VM->>PB: 保留完整最终文本
            VM-->>U: 未找到原输入位置，结果已复制
        end
    end
```

### 17.5 兼容、变更点与验证

- 新安装默认值从 `Control + Shift + Space` 调整为 `Fn`；已有用户显式保存的快捷键不迁移、不覆盖。
- 发布版本提升为 `0.1.3 (4)`，安装包与 ZIP 必须携带该版本，便于区分包含跨应用写入能力的构建。
- 创建 `mac-app/Sources/VoiceInput/CrossApplicationTextInputClient.swift`；修改 `ShortcutStateMachine.swift`、`ApplicationModel.swift`、`SettingsView.swift`、`RecorderPanel.swift`、`Info.plist` 与发布验证脚本。
- `UT-032` 验证默认 Fn、普通组合兼容和插入结果语义；`UI-041` 验证设置页真实辅助功能状态；`UI-042` 以物理键盘和外部普通文本框验收全局触发、写回、剪贴板降级与安全字段门禁。
- 自动化不能模拟物理 Fn 或替用户接受 TCC 权限；缺少用户授权时必须把 `UI-042` 记录为阻塞，不能用源码检查或窗口内按键冒充通过。

本节由用户 2026-08-09“快捷键全局有效并支持 Fn 类快捷键”的明确实现要求批准，无待决产品范围。

## 18. 2026-08-10 独立全局录音浮层技术契约

### 18.1 分层与窗口配置

- 新增 `RecorderOverlayWindowController`，由 `VoiceInputAppCoordinator` 在主 Scene 出现时创建并强引用；Coordinator 同时持有唯一 `ApplicationModel`，控制器订阅 `recorderState`，不复制业务状态。这样可避免 SwiftUI 重建 `App` 值时丢失窗口控制器。
- 窗口使用视觉无标题栏的 `NSPanel`，样式包含 `.titled`、`.fullSizeContentView` 与 `.nonactivatingPanel`；标题栏透明、标题与交通灯隐藏，但保留独立 Accessibility Window 语义。`hidesOnDeactivate=false`、`becomesKeyOnlyIfNeeded=true`，显示路径只调用窗口排序，不调用 `NSApp.activate`、`makeKey` 或 `makeMain`。
- 窗口层级为 `.floating`，`collectionBehavior` 包含 `.canJoinAllSpaces`、`.fullScreenAuxiliary` 与 `.transient`。根视图使用透明 `450 × 129` 宿主承载带阴影的 `410 × 89` `RecorderPanel`，避免阴影被窗口边缘裁剪。
- `ContentView` 删除原有底部 `RecorderPanel` Overlay，保留主窗口内部 Toast；因此任何状态只存在一个录音面板。

### 18.2 可见性与定位契约

| 输入 | 行为 | 焦点约束 | 降级 |
| --- | --- | --- | --- |
| `recorderState == .idle` | `orderOut` 隐藏面板 | 不改变当前 App | 重复隐藏幂等 |
| 非待命状态 | 重新定位后 `orderFrontRegardless` | 不激活声流、不成为 Key/Main Window | 无可用屏幕时不崩溃并保持隐藏 |
| 显示器或 Space 变化 | 下次可见状态重新解析鼠标所在屏幕 | 外部输入目标不变 | 无匹配屏幕时使用 `NSScreen.main` 或首个屏幕 |

面板的可见区域底边距为 `24pt`，水平居中于目标屏幕 `visibleFrame`。窗口标题和标识固定为“声流录音状态”与 `recorder-overlay`，供 Accessibility/Computer Use 区分主窗口与状态浮层。

```mermaid
sequenceDiagram
    participant HK as 全局快捷键
    participant VM as ApplicationModel
    participant WC as RecorderOverlayWindowController
    participant WS as macOS WindowServer
    participant IM as 前台外部应用
    HK->>VM: 开始录音
    VM-->>WC: recorderState=recording
    WC->>WS: 定位当前屏幕并 orderFrontRegardless
    WS-->>IM: 浮层可见，原窗口仍为前台
    VM-->>WC: processing / success / blocked
    WC->>WS: 原位更新内容
    alt 状态回到 idle
        VM-->>WC: recorderState=idle
        WC->>WS: orderOut
    else Space 或全屏切换
        WS-->>WC: 通过 collectionBehavior 保持辅助可见
    end
```

### 18.3 兼容、版本与验证

- 该变更不修改 ASR、改写、目标捕获、文本写回或权限逻辑；只改变现有 `RecorderPanel` 的窗口承载方式。
- 发布版本提升为 `0.1.4 (5)`；创建 `RecorderOverlayWindowController.swift`，修改 `VoiceInputApp.swift`、`ContentView.swift`、`Info.plist` 与发布验证脚本。
- `UI-043` 必须使用真实 Release App、macOS WindowServer 和前台 TextEdit 验证独立窗口、焦点不变、主窗口不前置及待命隐藏；截图必须进入仓库并在 `test-report.md` 内联。全屏或多 Space 环境不可安全自动化时单独标记未覆盖，不得从源码推断通过。

本节由用户 2026-08-10“前台语音输入时看不到语音处理弹窗”的明确实现要求批准。

## 19. 2026-08-10 版本展示与强制打包技术契约

- `VoiceInputCore.ApplicationVersion` 从显式字典解析 `CFBundleShortVersionString` 与 `CFBundleVersion`，向 UI 提供稳定的 `displayName` 和可访问性描述；字段缺失时返回“开发构建”，不猜测版本。
- `SettingsView` 只读取 `Bundle.main.infoDictionary`，在“系统”分组展示版本，不把版本复制到 `UserDefaults` 或 `ApplicationModel`，避免运行时状态与安装包元数据漂移。
- 本轮 `Info.plist` 提升为 `0.1.5 (6)`，`verify-release-app.sh` 同步检查；任务于 2026-08-11 完成交付，ZIP 固定命名为 `VoiceInput-0.1.5-arm64-20260811.zip`。
- 交付顺序固定为：递增版本 → 核心测试与 Release 构建 → 构建 App → 发布包门禁 → 生成/校验 ZIP → 安装 → 二进制哈希一致性 → 真实设置页 UI-044。任一步失败都保留未完成状态。

```mermaid
sequenceDiagram
    participant SRC as Info.plist 与源码
    participant BUILD as build-app.sh
    participant DIST as dist/VoiceInput.app 与 ZIP
    participant INST as /Applications/VoiceInput.app
    participant UI as 设置页
    participant TEST as 发布门禁
    SRC->>BUILD: 版本 0.1.5 (6)
    BUILD->>DIST: 生成并签名 Release App
    TEST->>DIST: 校验版本、签名、图标与 ZIP
    alt 发布包通过
        DIST->>INST: 安装同一构建
        TEST->>INST: 比较版本与二进制 SHA-256
        INST->>UI: Bundle.main 读取版本
        UI-->>TEST: 展示 0.1.5 (6)
    else 任一门禁失败
        TEST-->>SRC: 阻止完成并修正
    end
```

本节由用户 2026-08-10“每次执行完成后重新打包并在应用设置中展示新版本”的明确实现要求批准。

## 20. 2026-08-11 确定性模拟、完成时目标与 Fn Toggle 技术契约

### 20.1 核心配置与安全门禁

- 新增 `QASimulatedInputConfiguration`，只解析同时包含 `--qa-defaults-suite VoiceInputQA.<UUID>` 与非空 `--qa-simulated-input <text>` 的进程参数；可选 `--qa-target-bundle-id <bundle-id>` 和受上下界限制的 `--qa-simulation-delay-ms <milliseconds>`。未满足隔离域、正文为空或延迟非法时返回 `nil`，生产启动不触发。
- 模拟正文只驻留内存并进入目标应用/隔离会话结果，不写诊断日志；诊断只记录 `qa_simulation.started/completed`、字符数和插入结果枚举。模拟路径固定 `persistOverride=false`，不得读取或写入生产历史。
- `ApplicationModel` 的模拟调度发送与 Fn 相同的 `pressed → released → pressed` 事件：第一次进入不启动 `AudioRecorder`/`RealtimeASRClient` 的确定性录音态，释放被 Toggle 忽略，第二次进入现有 `finishRecording()` 与 `completeRecording()` 结果链路。

### 20.2 完成时输入目标解析

- `CrossApplicationTextInputClient` 增加按 bundle identifier 捕获目标的 QA 能力；实现仍只读取目标 PID、焦点元素和安全子角色，不读取输入框正文。
- `CompletionTextInputTargetPolicy` 对完成时捕获结果执行固定选择：当前普通目标优先；当前为安全字段时禁止自动写入；当前不可用时回退开始目标；两者都不可用时走剪贴板。
- `completeRecording()` 在计算最终文字后重新调用当前焦点捕获，再按策略选择写入目标；结果只插入一次。AX `kAXSelectedTextAttribute` 失败时继续使用定向 `Command+V`，最终失败保留完整剪贴板。

### 20.3 Fn 有效模式与界面一致性

- `ShortcutConfiguration.effectiveMode(configuredMode:)` 对单独 Fn 永远返回 `.toggle`，普通组合原样返回用户配置。`ShortcutConfigurationStore.loadMode()` 的全新默认值改为 `.toggle`。
- App 初始化或保存 Fn 时把旧 `.hold` 迁移为 `.toggle`；`handleShortcut`、`RecorderPanel` 和 `SettingsView` 统一读取有效模式。Fn 的触发方式 Picker 禁用并带说明，普通组合保持可编辑。
- 任何开始录音失败路径都重置 `ShortcutStateMachine`，避免权限/配置错误后需要多按一次 Fn 才能重试。

### 20.4 版本、验证与失败分支

- 本轮版本为 `0.1.6 (7)`，ZIP 为 `VoiceInput-0.1.6-arm64-20260811.zip`。继续执行核心测试、Release、发布包、ZIP、安装哈希和设置页版本门禁。
- 当前钥匙串没有有效代码签名身份；Release 默认 ad-hoc 签名。自动模拟与 UI 状态可完整验证，但真实 Accessibility 写入和物理 Fn 仍以最终安装包的 `AXIsProcessTrusted()` 为准，未授权时必须报告阻塞。

```mermaid
sequenceDiagram
    participant QA as QA 参数解析
    participant SM as Fn 状态机
    participant VM as ApplicationModel
    participant CUR as 完成时当前目标
    participant START as 开始时目标
    participant OUT as 输入框或剪贴板
    QA->>SM: pressed
    SM->>VM: start（绕过麦克风/云端）
    QA->>SM: released
    SM-->>VM: none
    QA->>SM: pressed
    SM->>VM: stop → completeRecording
    VM->>CUR: 捕获当前焦点
    alt 当前目标可用
        CUR->>OUT: 写入当前输入框
    else 当前安全字段
        VM->>OUT: 只复制，不自动输入
    else 当前不可用且开始目标可用
        VM->>START: 回退写入
    else 两者不可用
        VM->>OUT: 完整复制并反馈
    end
```

本节由用户 2026-08-11 的明确实现要求批准。

## 21. 2026-08-11 本地稳定代码签名技术契约

### 21.1 身份解析与失败策略

- 新增可复用的 shell 签名策略：未设置 `VOICEINPUT_SIGNING_IDENTITY` 时精确查找登录钥匙串中的 `VoiceInput Local Code Signing`；显式指定其他身份时同样要求 `security find-identity -p codesigning` 可验证；找不到时立即退出，不进入签名和产物替换阶段。
- `VOICEINPUT_SIGNING_IDENTITY=-` 是唯一的 ad-hoc 入口，仅用于隔离诊断。正式发布验证脚本必须拒绝 `Signature=adhoc`，防止诊断构建被误装为交付版本。
- 身份模式分为 `adhoc`、`local` 与 `developer-id`：前两类使用 `--timestamp=none`，只有 `Developer ID Application:*` 使用 `--timestamp`。构建输出只显示身份名称与模式，不处理或输出私钥、口令。

### 21.2 指定要求与发布门禁

- Release App 必须通过 `codesign --verify --deep --strict`，签名信息存在非空 `Authority`，并且 `codesign -dr -` 的指定要求不包含 `cdhash`。本地身份应显示 `Authority=VoiceInput Local Code Signing`；Developer ID 允许显示对应 Apple 身份。
- 构建先在 `.VoiceInput.app.tmp` 完成编译、组包和签名，所有身份检查与签名成功后才替换 `dist/VoiceInput.app`。缺失身份或签名失败不得删除上一份可用正式产物。
- 本轮版本提升为 `0.1.7 (8)`，ZIP 为 `VoiceInput-0.1.7-arm64-20260811.zip`；安装后继续执行源码、`dist`、`/Applications`、设置页、验证脚本、ZIP 文件名与主二进制 SHA-256 一致性门禁。

```mermaid
sequenceDiagram
    participant BUILD as build-app.sh
    participant KC as 登录钥匙串
    participant SIGN as codesign
    participant DIST as dist/VoiceInput.app
    participant INST as /Applications/VoiceInput.app
    participant VERIFY as 发布与 UI 门禁
    BUILD->>KC: 解析显式身份或默认本地身份
    alt 身份缺失或无效
        KC-->>BUILD: 无有效 identity
        BUILD-->>BUILD: 失败退出并保留旧产物
    else 身份有效
        KC-->>BUILD: VoiceInput Local Code Signing
        BUILD->>SIGN: 签名临时 App（无 Apple 时间戳）
        SIGN-->>BUILD: 严格验证通过
        BUILD->>DIST: 原子替换正式产物
        VERIFY->>DIST: Authority、非 ad-hoc、DR 非 cdhash
        alt 发布门禁通过
            DIST->>INST: 安装同一构建
            VERIFY->>INST: 版本、哈希与真实设置页
        else 任一门禁失败
            VERIFY-->>BUILD: 阻止交付并记录失败
        end
    end
```

本节由用户完成稳定身份创建后“继续执行”的明确指令批准。

## 22. 2026-08-11 千问改写关闭思考模式技术契约

### 22.1 请求协议

- `RewriteRequestBuilder.request` 与 `ModelValidationRequestBuilder.rewriteRequest` 继续调用当前阿里云百炼 OpenAI 兼容 `/chat/completions` 端点，并在请求体顶层增加布尔字段 `"enable_thinking": false`。
- `enable_thinking` 与 `model`、`messages`、`temperature`、`response_format`、`stream` 同级；不得嵌套到 `messages`、`response_format` 或伪造的 `extra_body` 中，也不得使用 `/no_think` 提示词代替。
- 正式改写继续使用 `temperature=0`、`response_format={"type":"json_object"}` 与 `stream=false`；连接验证继续使用 `max_tokens=1`。响应解析、超时、诊断脱敏和原声回退保持不变。

### 22.2 集成与兼容

- 新增 `VoiceInputRewriteIntegrationTests` 可执行测试入口，必须通过生产 `RewriteRequestBuilder` 构造请求并通过生产解析器读取响应；配置从显式 `--config` 指定的现有本地模型配置读取，测试正文和保护词从忽略的 `.env.integration.local` 读取。
- 探针只输出模型、脱敏 host/path、HTTP 状态、字段/约束布尔值、耗时和退出状态；不输出 API Key、Authorization、原始正文或改写正文。
- 服务端响应必须为 HTTP 2xx，四个结构化字段可解析，`reasoning_content` 为空且 `usage.output_tokens_details.reasoning_tokens` 缺失或为 `0`。若服务端不返回 usage 明细，以空 `reasoning_content` 与请求字段证据共同验收，不猜测未返回的 token 数。
- 本轮版本提升为 `0.1.8 (9)`，ZIP 命名为 `VoiceInput-0.1.8-arm64-20260811.zip`；继续执行稳定签名、发布验证、ZIP 完整性、安装哈希和真实设置页版本门禁。

```mermaid
sequenceDiagram
    participant APP as VoiceInput
    participant BUILD as RewriteRequestBuilder
    participant QWEN as 阿里云百炼 qwen-plus
    participant PARSE as RewriteResponseParser
    APP->>BUILD: 最终原声与保守改写配置
    BUILD->>QWEN: chat/completions + enable_thinking=false
    alt HTTP 2xx 且 JSON 合法
        QWEN-->>PARSE: content JSON；无 reasoning_content
        PARSE-->>APP: RewriteResult
    else HTTP/结构/约束失败
        QWEN-->>APP: 脱敏错误
        APP->>APP: 回退本次原声
    end
```

本节由用户 2026-08-11 的明确实现要求批准。

## 23. 2026-08-11 千问 Flash 默认与当前配置切换

### 配置与兼容边界

- `ModelConfiguration.default.rewrite` 与 `LocalModelConfiguration.default.rewrite.model` 从 `.qwenPlus` 改为 `.qwenFlash`，确保新安装和配置文件缺失时使用低延迟改写模型。
- `RewriteModel.qwenPlus`、显示名称、Picker 选项和解码兼容保持不变，用户仍可手动回退；不得通过自动迁移覆盖未来用户主动选择的 Plus。
- 当前机器的 `~/Library/Application Support/VoiceInput/model-config.json` 只把 `rewrite.model` 原子改为 `qwen-flash`，保留 `version`、ASR、Base URL 和两个 API Key，写后权限继续为 `0600`。
- `RewriteRequestBuilder` 和 `ModelValidationRequestBuilder` 不分模型复用现有请求契约，因此 Flash 继续获得顶层 `enable_thinking=false`、正式请求 `temperature=0` 与 `response_format=json_object`。

### 测试与发布

- `UT-039` 固化两个默认配置入口均为 Flash；已有独立保存测试继续证明 Plus/Flash 均可持久化，不删除兼容分支。
- `VoiceInputRewriteIntegrationTests` 增加 `--expected-model qwen-flash`，在网络调用前校验当前配置，避免仍用 Plus 却误报 Flash 通过；真实结果继续验证四字段、生产解析、空 reasoning 和保护词。
- `UI-053` 使用覆盖安装后的正式 App 读取设置页 Picker 与版本；两张相邻证据分别显示“千问 Flash”和 `0.1.9 (10)`，AX 树同时读取两个检查点，API Key 只允许掩码显示。

本节不增加端点、依赖或数据迁移。失败恢复仍是把设置页模型改回“千问 Plus”并保存，或把本地配置的 `rewrite.model` 恢复为 `qwen-plus`。

## 24. 2026-08-14 Web/Electron 输入框写入可靠性修复

### 24.1 根因与边界

`AXUIElementSetAttributeValue(..., kAXSelectedTextAttribute, ...) == .success` 只证明目标无障碍元素接受了设置请求，不证明 WebView、Electron 或自定义编辑器已把文本写入内部编辑状态。现有实现把这个返回值直接映射为 `.inserted`，因此出现“日志显示写入成功，用户输入框仍为空”的假成功。

本修复不读取目标正文，不通过对比整个文本值验证写入，不扩大屏幕或上下文访问范围。

### 24.2 写入策略

`CrossApplicationTextInsertionPlan.default` 固定三步尝试顺序：

1. `.clipboardPaste`：把同一最终文本写入系统剪贴板；若捕获目标尚非前台，则通过 `NSWorkspace.OpenConfiguration(activates=true)` 请求系统激活现有目标应用，最多等待 `750ms`。只有 `NSWorkspace.shared.frontmostApplication.processIdentifier` 与捕获 PID 精确相等时，才从 `cghidEventTap` 发送 `Command+V`；成功建立与发送粘贴事件后返回 `.pasted`，使 Web/Electron 编辑器走正常粘贴和 `input` 事件路径。
2. `.unicodeTyping`：仅在剪贴板或粘贴事件无法建立、且同一前台 PID 门禁仍通过时，将最终文本通过 `CGEvent.keyboardSetUnicodeString` 从 `cghidEventTap` 发送到目标；成功建立并发送事件后返回 `.typed`。
3. `.accessibilitySelectedText`：仅在无法建立前两种键盘事件时，对已授权且已捕获的普通文本元素尝试 `kAXSelectedTextAttribute`；成功时返回 `.inserted`。

若目标不存在、已终止、辅助功能不可用、激活被系统拒绝或前台 PID 在发送前发生变化，则禁止全部全局键盘事件；剪贴板写入成功时返回 `.copiedToClipboard` 并提示用户手动粘贴。该失败关闭门禁防止文本误落到当前前台的其他应用。

安全文本框仍在捕获阶段阻止；当前目标、开始目标和不可用决策不变；改写失败时仍使用本次原声文本；历史、统计、日志脱敏和取消语义不变。

```mermaid
sequenceDiagram
    participant R as 改写结果
    participant M as ApplicationModel
    participant P as CrossApplicationTextInsertionPlan
    participant PB as 系统剪贴板
    participant WS as NSWorkspace
    participant CG as macOS CGEvent
    participant AX as macOS Accessibility
    participant T as Web/Electron 或原生输入框
    R-->>M: 最终文本
    M->>M: 选择当前或开始时普通目标
    M->>P: 按默认计划尝试
    P->>PB: 写入完整最终文本
    P->>WS: 必要时请求激活捕获目标
    WS-->>P: 读取实际前台 PID
    alt 前台 PID 等于捕获目标 PID
        P->>CG: 从 HID 通道发送 Command+V
        CG-->>T: 正常粘贴与 input 事件
        P-->>M: pasted
    else 前台 PID 不一致、不可用或激活超时
        P-->>M: copiedToClipboard
        M-->>T: 提示手动粘贴，不发送按键
    end
```

### 24.3 兼容性与变更点

- 新增 `CrossApplicationTextInsertionPlan.swift` 固化可测试的尝试顺序；新增 `CrossApplicationTextTargetGate.swift` 以纯函数覆盖目标 PID 与前台 PID 一致、不同和缺失三种决策。
- `CrossApplicationTextInputClient.insert` 使用 `NSWorkspace` 的现行激活配置，并在每次全局事件发送前复核前台 PID；不改变 `ApplicationModel.completeRecording` 的调用形状。
- 本轮只清空并写入剪贴板文本，不读取用户原剪贴板，不新增延时恢复任务或额外状态；当自动粘贴失败时，最终文本已可供用户手动粘贴。
