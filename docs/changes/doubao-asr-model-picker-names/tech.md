---
change_id: doubao-asr-model-picker-names
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 已批准
updated_at: 2026-08-14
---

# 豆包 ASR 配置与模型具体名称技术设计

## 1. 范围与非目标

- 扩展 `ASRModel` 元数据、设置页选择器和安全切换策略。
- 在 `VoiceInputCore` 实现豆包 WebSocket V1 二进制帧、Gzip、结果解析和音频分包状态机。
- 让 `RealtimeASRClient` 与连接验证按模型选择千问或豆包协议。
- 不增加第三方依赖、旧版双凭据、动态模型列表、多配置或豆包 LLM。

## 2. 当前系统与约定

- `LocalModelConfiguration` 的 ASR 阶段已有 `model / baseURL / apiKey`，足以保存豆包新版单 Key 配置；保持 `version = 1`。
- `AudioRecorder` 已输出 16 kHz、16-bit、单声道 PCM。
- `RealtimeASRClient` 当前只实现千问文本事件；改写在最终 ASR 完成后串行执行。
- 连接验证通过 `ModelValidationRequestBuilder` 和 WebSocket probe 发起真实最小请求。
- 新协议代码放入 `VoiceInputCore`，便于无网络单元测试；网络生命周期继续归 `VoiceInput` target。

## 3. 分层架构

```mermaid
flowchart LR
    UI[SettingsView] --> AM[ApplicationModel]
    AM --> MS[ASRModelSwitchPolicy]
    AM --> STORE[LocalModelConfigurationStore]
    AM --> CLIENT[RealtimeASRClient]
    CLIENT --> REQ[ModelValidationRequestBuilder]
    CLIENT --> QWEN[QwenRealtimeASRMessageBuilder]
    CLIENT --> DB[DoubaoRealtimeASRProtocol]
    DB --> WS[火山引擎 WebSocket]
    CLIENT --> PIPE[现有 ASR 后处理与改写]
```

- `ASRModel`：产品名称、精确标识、供应商、默认地址和协议类型。
- `ASRModelSwitchPolicy`：纯函数计算模型切换后的地址与密钥草稿。
- `ModelValidationRequestBuilder`：构建供应商对应 URL 和鉴权头。
- `DoubaoRealtimeASRProtocol`：帧编解码、Gzip、请求 JSON、结果事件和音频发送门禁。
- `RealtimeASRClient`：WebSocket 生命周期、发送队列、协议分派、最终结果与错误回调。
- `ModelConnectionValidator`：发送供应商初始化帧并等待协议级确认。

## 4. 协议契约

### 4.1 连接与鉴权

| 项目 | 千问 | 豆包 |
| --- | --- | --- |
| URL | 现有 Realtime URL 加 `model` 查询参数 | `wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async` |
| 鉴权 | `Authorization: Bearer <key>` | `X-Api-Key: <key>` |
| 资源 | 模型查询参数 | `X-Api-Resource-Id: volc.seedasr.sauc.duration` |
| 追踪 | 现有事件 ID | `X-Api-Request-Id`、`X-Api-Connect-Id` 使用 UUID；`X-Api-Sequence: -1` |
| 初始化 | JSON `session.update` | V1 二进制 full client request |

请求不得记录任何鉴权头。日志只保留模型、host、path、事件、字符数、字节数、耗时和脱敏错误类别。

### 4.2 豆包二进制帧

- 所有整数使用大端。
- 固定 4 字节 Header：协议版本 `1`、Header 大小 `1`。
- full client request：message type `0x1`、JSON serialization `0x1`、Gzip `0x1`。
- audio-only request：message type `0x2`、无 serialization、Gzip `0x1`；最后一包使用 flags `0x2`。
- full server response：message type `0x9`；读取可选 sequence、payload size，按 compression 解压并解析 JSON。
- error response：message type `0xF`；读取错误码、消息长度与 UTF-8 文本，对外映射为脱敏错误。
- 客户端拒绝越界长度、未知压缩、无效 JSON、无效 UTF-8 与不支持的消息类型。

初始化 JSON：

```json
{
  "user": {"uid": "voiceinput"},
  "audio": {"format": "pcm", "codec": "raw", "rate": 16000, "bits": 16, "channel": 1},
  "request": {
    "model_name": "bigmodel",
    "enable_nonstream": true,
    "enable_itn": true,
    "enable_punc": true,
    "show_utterances": true,
    "result_type": "full"
  }
}
```

### 4.3 音频、顺序与结束

- 豆包发送门禁在初始化响应前缓存音频。
- 将录音器的小块 PCM 合并为约 `100ms`、即 `3200` 字节的协议音频包。
- 始终暂留最新完整包；收到下一包时发送前一包，结束时把暂留包或不足 `100ms` 的尾包标记为最后一包，确保真实音频承载结束标记。
- 初始化 → 音频包按采集顺序 → 最后一包，不重排、不重试已发送音频。
- 取消立即关闭连接并丢弃缓存；结束后最多等待 `20s` 最终结果。
- WebSocket 不做透明重连，避免重复音频和重复文本；失败由用户重新录音。

### 4.4 结果与状态

- `result.text` 非空且服务端未标记最后响应：映射为增量全量文本。
- 最后响应中的非空 `result.text`：映射为最终文本并结束会话。
- 无结果的首个正常响应：映射为会话已就绪，释放音频门禁。
- 最后响应为空：映射 `emptyASRResult`。
- 错误帧、握手失败、鉴权/权限、超时和解析失败终止本次 ASR；不进入改写。

### 4.5 连接验证

- 千问验证保持现有 `session.updated` 门禁。
- 豆包验证建立正式 WebSocket，发送 full client request，收到首个可解析正常 server response 即成功；随后正常关闭。
- HTTP 401/403 映射为鉴权或资源权限错误；404 为地址或模型不存在；其他错误沿用脱敏映射。
- 验证不发送麦克风正文、不保存配置、不修改另一阶段。

## 5. 数据契约

- `ASRModel` 新增 raw value `volc.seedasr.sauc.duration`。
- `ASRModel.supportedLiveInputCases` 为千问和豆包两个正式支持项。
- 每个模型提供 `selectionLabel` 与 `defaultBaseURL`；`rawValue` 必须等于真实请求标识。
- `LocalModelConfiguration.version` 保持 `1`；旧 JSON 可直接解码，新 JSON 对旧版本应用不保证识别豆包枚举，符合向前升级边界。
- 文件目录和文件权限继续为 `0700 / 0600`，保存 ASR 不覆盖改写。

## 6. 核心流程

1. 设置页选择模型，调用 `ASRModelSwitchPolicy`。
2. 跨供应商时设置目标默认地址、清空密钥；同供应商模型切换仅设置默认地址。
3. 验证时构建供应商请求并运行对应协议 probe。
4. 保存后下一次录音读取已保存 ASR 配置。
5. `RealtimeASRClient` 建立连接并发送供应商初始化消息。
6. 录音 PCM 进入供应商发送门禁；豆包完成 100ms 分包和最后一包标记。
7. 增量文本进入现有 `LeadingSpeechFillerSanitizer` 后更新浮层。
8. 最终原声进入现有 `finishProcessing`；改写失败继续回退原声。

## 7. 变更点

| 动作 | 文件 | 责任 |
| --- | --- | --- |
| 修改 | `mac-app/Sources/VoiceInputCore/ModelConfiguration.swift` | 豆包模型元数据、列表具体名称、默认地址 |
| 新增 | `mac-app/Sources/VoiceInputCore/ASRModelSwitchPolicy.swift` | 安全切换纯逻辑 |
| 新增 | `mac-app/Sources/VoiceInputCore/DoubaoRealtimeASRProtocol.swift` | Gzip、二进制帧、解析、分包门禁 |
| 修改 | `mac-app/Sources/VoiceInputCore/ModelValidationRequestBuilder.swift` | 供应商请求与地址校验 |
| 修改 | `mac-app/Sources/VoiceInput/SpeechPipelineClients.swift` | 运行时协议分派 |
| 修改 | `mac-app/Sources/VoiceInput/ModelConnectionValidator.swift` | 豆包真实连接验证 |
| 修改 | `mac-app/Sources/VoiceInput/ApplicationModel.swift` | 应用安全切换策略 |
| 修改 | `mac-app/Sources/VoiceInput/SettingsView.swift` | ASR Picker、具体名称和动态凭据说明 |
| 修改 | `mac-app/Tests/VoiceInputCoreTests/main.swift` | 新协议与配置测试 |
| 新增 | `mac-app/Tests/VoiceInputDoubaoASRIntegrationTests/main.swift` | 复用生产协议核心的真实豆包 ASR 集成测试 |
| 修改 | `mac-app/Package.swift`、`.env.integration.example` | 注册可执行测试入口并说明本地秘密变量 |

## 8. 取舍

- 选择原生实现协议而非引入 SDK，保持 SwiftPM 依赖为零并复用现有 `URLSessionWebSocketTask`；代价是必须完整测试帧边界和 Gzip。
- 选择新版单 Key，避免扩展配置 schema；旧控制台用户需升级或后续单独设计双凭据。
- 选择 100ms 客户端分包并暂留一包，首字可能增加约 100ms，但能可靠地把最后标记附在真实音频上。

## 9. 验证计划

- 单元：模型元数据、切换策略、请求头、Gzip 往返、帧字节、服务端响应/错误解析、音频分包顺序和最后包。
- 真实 API：豆包正式端点完成鉴权、初始化、合成中文 PCM 输入、增量/最终结果；千问 ASR 与千问 Flash 回归。
- UI：正式安装包中展开两个模型列表，检查完整名称；验证切换清空密钥与地址；使用豆包完成真实录音。
- 发布：递增版本，核心测试、签名策略、Release、验证脚本、ZIP、安装和 SHA-256 门禁。

## 10. 批准

| 项目 | 状态 |
| --- | --- |
| 开放决定 | 无 |
| 文档状态 | 已批准 |
| 评审人 | 用户 |
| 更新日期 | 2026-08-14 |
| 批准依据 | 用户在产品规格后回复“开始执行”；技术方案遵循已选直连正式 WebSocket |
