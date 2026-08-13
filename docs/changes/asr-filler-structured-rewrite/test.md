---
change_id: asr-filler-structured-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 已批准
updated_at: 2026-08-12
---

# 开头口头词过滤与自适应排版测试设计

## 1. 范围、输入与环境

覆盖开头口头词边界、实时展示、改写输入、失败降级、完整原声历史、三类自适应排版、语义保护、真实模型、真实麦克风/ASR、TextEdit 直接输入、剪贴板保持和发布一致性。

环境为 Apple Silicon macOS 当前登录图形会话；正式 UI 使用 `/Applications/VoiceInput.app`、固定非敏感中文 QA 语音/文本和隔离 `VoiceInputQA.*` 偏好域。报告不得包含 API Key、音频、真实用户转写、改写正文或用户剪贴板正文。

## 2. 需求与风险追踪

| 需求 | 风险 | 用例 |
| --- | --- | --- |
| REQ-001 | 只隐藏 UI、失败降级恢复“嗯。”、误删“额头”、原声丢失 | UT-042、UT-044、UI-005 |
| REQ-002 | 所有内容都列表化、编号不连续、并列事项被伪造顺序、总领句被误当成引言删除 | UT-043、UT-045、API-004、UI-006 |
| REQ-003 | 新增事项、丢失目的/动作/范围/数量/数字/否定/专名、原声模式被排版 | UT-043、UT-044、UT-045、API-004、UI-006 |

## 3. 外部依赖矩阵

| 依赖 | 用途 | 环境/端点 | 配置与权限 | 敏感性 | 状态 | 副作用与清理 | 用例 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Qwen3 Realtime ASR | 真实首批 partial | 本机配置 `qwen3-asr-flash-realtime`，DashScope Realtime `wss` | 本机 `model-config.json` 中 ASR API Key；麦克风、网络 | Key、音频、正文敏感 | 已确认配置；执行时动态验证 | 截图后按 Esc 取消会话；不保存音频 | UI-005 |
| qwen-flash | 内容感知排版 | 本机配置 `https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions` | 本机改写 API Key；网络 | Key、请求/响应正文敏感 | 已确认配置 | 无服务端持久副作用；仅固定 QA 输入 | API-004 |
| `.env.integration.local` | 三类固定模型输入与保护词 | 仓库根目录，已被 `.gitignore` 忽略 | 新增变量名；值为固定非敏感 QA 数据 | 文件本地，不提交 | 已存在；实施时补齐 | 保留为可重复测试夹具 | API-004 |
| macOS 麦克风与扬声器 | 用系统语音合成产生可重复可听输入并由真实麦克风采集 | 当前 Mac | VoiceInput 麦克风授权；系统音量可听 | 只使用固定 QA 语句 | 执行时确认；不可用则阻塞 | 停止语音、按 Esc 取消录音 | UI-005 |
| Accessibility / TextEdit | 真实跨应用输入 | 正式安装包与 TextEdit 普通文本区 | 辅助功能授权 | 固定 QA 文本 | 执行时确认 | 关闭未保存测试文档 | UI-006 |
| WindowServer / Computer Use | 操作和截图 | 当前图形会话 | 无变量 | 截图不得含敏感内容 | 已具备 | 退出 QA 进程 | UI-005、UI-006 |
| `NSPasteboard.general` | 验证不复制 | 当前用户会话 | 无变量 | 不读取/记录正文，只记录计数与 SHA-256 | 执行时确认 | 应保持不变 | UI-006 |

确认结果：模型 ID、端点、API Key 配置状态、本地环境文件、测试数据可安全清理规则均已由本机现状确认；不需要用户在聊天中提供密钥。若麦克风、扬声器回采、网络、配额或权限不可用，对应用例记为“阻塞”，不得以 Mock 替代。

## 4. 单元用例

### UT-042 开头口头词边界

- 目标：证明独立 `嗯`、`呃`、`额` 只在全文开头被清理，内部和组成其他词时保留。
- 输入：`嗯。`、`嗯，呃，今天开会`、` 额……正文 `、`嗯哼，我知道了`、`额头有点热`、`今天嗯了一声`。
- 预期：前三类分别为空、`今天开会`、`正文`；后三类原义不变；重复清理幂等。
- 边界/自动化：`LeadingSpeechFillerSanitizer`；`swift run --package-path mac-app -c release VoiceInputCoreTests`。

### UT-043 排版提示词契约

- 目标：证明正式改写请求明确包含有序、无序、分段、单段和禁止扩写规则，且原有语义保护、`enable_thinking=false`、JSON 四字段不变。
- 输入：固定含三项步骤的原声、`.rewrite` 模式。
- 预期：反序列化请求体后找到所有结构规则；请求仍为 `temperature=0` 和 `response_format=json_object`。
- 边界/自动化：`RewriteRequestBuilder.request`；核心测试命令同上。

### UT-044 原声与可输入正文分离

- 目标：证明历史保留完整模型原声，原声模式和改写降级使用清理正文，改写成功使用模型结果。
- 输入：`rawText=嗯。今天开会`、`preparedText=今天开会`，分别构造无改写与有改写结果。
- 预期：两种结果 `rawText` 都保留完整原声；无改写 `rewrittenText=今天开会`；有改写使用模型正文；prepared 为空时被应用层拒绝。
- 边界/自动化：`SpeechResultFactory` 与应用完成门禁；核心测试命令同上。

### UT-045 原文总领句保护

- 目标：证明模型把总领句遗漏或替换成新标题时，最终结果仍恢复原文总领句；模型已保留时不重复；普通文本不改变。
- 输入：清理后的源文本分别包含“总领句＋第一点/第二点/第三点”和“冒号总领句＋三个并列事项”；构造直接从编号或项目开始、含模型自拟标题、行内编号、已含原总领句、无列表标记等结果。
- 预期：明确列表最终都恰好保留一次原文总领句并保留全部列表项；普通无列表文本保持模型结果；恢复后的词不再出现在 `removed_tokens`；重复保护幂等。
- 边界/自动化：`RewriteSemanticPreserver` 与 `RewriteRequestBuilder.parseResponse(_:sourceText:)`；核心测试命令同上。

## 5. 真实模型集成

### API-004 qwen-flash 自适应排版

- 命令：`swift run --package-path mac-app -c release VoiceInputRewriteIntegrationTests -- --config "$HOME/Library/Application Support/VoiceInput/model-config.json" --env .env.integration.local --expected-model qwen-flash --formatting-cases`。
- 环境变量：
  - `VOICEINPUT_FORMAT_ORDERED_TEXT`、`VOICEINPUT_FORMAT_ORDERED_TOKENS`
  - `VOICEINPUT_FORMAT_UNORDERED_TEXT`、`VOICEINPUT_FORMAT_UNORDERED_TOKENS`
  - `VOICEINPUT_FORMAT_SINGLE_TEXT`、`VOICEINPUT_FORMAT_SINGLE_TOKENS`
- 输入：三组固定非敏感中文测试正文；有序组包含原文总领句和三项明确编号；命令输出只记录字符数、保护词数量、结构布尔值、语义保护是否介入、HTTP 状态、耗时和退出状态。
- 预期输出：
  - 有序：第一非空行为原文总领句且句末为冒号，随后三行以连续 `1. `、`2. `、`3. ` 开头；总领句只出现一次，三个保护项按原顺序存在；
  - 无序：第一非空行为原文总领句且句末为冒号，随后三行以 `- ` 开头，不出现数字编号；
  - 单段：非空、无换行、无列表前缀；
  - 三组均为 HTTP 2xx、四字段 schema、生产解析成功、reasoning 为空、全部保护词保留。
- 约束：单请求 20 秒，总计 60 秒内；每组记录单项耗时和总耗时；失败后无远端清理动作。

## 6. UI 与系统集成

### UI-005 真实录音开头口头词不显示

- 启动：安装新 Release，打开 TextEdit 固定空白测试文档并保持普通文本区焦点。
- 操作：Computer Use 触发录音；用 macOS `say` 播放固定非敏感语句，开头含“嗯”，随后是正常正文；观察录音浮层首批 partial并截图，然后按 Esc 取消会话。
- 检查点：浮层不出现独立“嗯。”；正文出现后从实际内容开始；诊断日志可见真实 ASR session 与 partial 字符数但不含正文；无权限或无法回采则阻塞。
- 证据：`mac-app/qa/asr-filler-live-20260812.png`，在 `test-report.md` 对应用例内联。

### UI-006 结构化纯文本直接输入

- 前置：TextEdit 空白普通文本区；记录剪贴板 changeCount 与内容 SHA-256，不输出正文。
- 分层边界：结构化改写的真实 qwen-flash 结果由 API-004 验证；本用例使用隔离 `--qa-simulated-input` 注入同一结构形态，只验证正式安装包的多行纯文本与 macOS 输入边界，不把它冒充模型集成。
- 操作：以固定三项编号纯文本、`--qa-target-bundle-id com.apple.TextEdit` 和隔离偏好域启动正式安装包，等待自动直接输入。
- 检查点：TextEdit 得到连续三项编号纯文本；事项顺序与保护内容保持；无“已输入”提示；剪贴板 changeCount 与 SHA-256 不变；日志只记录长度、状态和耗时。
- 证据：`mac-app/qa/structured-rewrite-textedit-20260812.png`，报告内联。

## 7. 回归与发布

- 基线和最终：`swift run --package-path mac-app -c release VoiceInputCoreTests`，记录用例数、退出状态和耗时。
- Release：`mac-app/scripts/build-app.sh`。
- 发布验证：`mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app`。
- 版本：界面、dist/安装 `Info.plist`、脚本期望与 ZIP 文件名必须为 `0.1.12 (13)`。
- ZIP：`unzip -t` 通过；dist、ZIP 展开流和 `/Applications` 主二进制 SHA-256 一致。

## 8. 夹具、清理与证据

- `.env.integration.example` 只保存变量名和说明；真实固定值只写入忽略的 `.env.integration.local`。
- API 与 UI 报告不记录正文；截图只包含固定无敏感 QA 文本。
- 结束后停止 `say`、关闭 TextEdit 未保存测试文档、退出 QA 进程、删除隔离偏好域；不得覆盖或删除用户文档。
- `test-report.md` 必须记录环境、脱敏配置状态、输入类别、预期/实际结构、约束、单项/总耗时、命令、退出状态、异常、清理和未覆盖项，并用 Markdown 图片语法直接渲染两张截图。

## 9. 批准

- 状态：已批准。
- 审批人：用户（“执行”）。
- 日期：2026-08-12。
