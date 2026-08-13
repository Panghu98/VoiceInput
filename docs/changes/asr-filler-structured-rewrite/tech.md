---
change_id: asr-filler-structured-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 已批准
updated_at: 2026-08-12
---

# 开头口头词过滤与自适应排版技术设计

## 1. 范围与非目标

本设计只实现四项已批准行为：确定性清理开头独立口头词、让轻量改写根据内容关系选择纯文本结构、确定性保留有序列表前的原文总领句、在保留完整 ASR 原声的同时让展示与最终输入使用清理后的正文。

不修改 Qwen3 Realtime 的端点、事件族、PCM 格式、Manual 断句、超时或重试；不修改 `/chat/completions` 响应四字段；不增加偏好、数据迁移、富文本或应用专属格式。

## 2. 现有系统与约定

- `RealtimeASRClient` 解析 `conversation.item.input_audio_transcription.text` 与 `completed`，当前把服务端文本原样交给 `ApplicationModel.liveTranscript`。
- `ApplicationModel.finishRecording()` 等到 `session.finished` 后，把同一个 `rawText` 同时用于改写、降级和历史。
- `RewriteRequestBuilder` 生成 `temperature=0`、`enable_thinking=false`、`response_format=json_object` 的 `/chat/completions` 请求。
- `SpeechResultFactory` 选择改写结果或原声并创建 `InputHistoryEntry`。
- 自动输入使用 Accessibility/Unicode 事件，不访问 `NSPasteboard`。

日志只允许记录字符数、阶段、模型、状态、耗时和错误类别；清理前后正文、请求内容和响应内容都不得进入日志。

## 3. 分层架构

| 层 | 组件 | 职责 | 依赖方向 |
| --- | --- | --- | --- |
| 核心规则 | `LeadingSpeechFillerSanitizer` | 把完整模型原声转换为可展示、可改写、可降级输入的正文 | 只依赖 Foundation |
| ASR 边界 | `RealtimeASRClient` | 保留服务端原始 partial/final；回调前应用清理规则 | 依赖核心规则，不改变 WebSocket 协议 |
| 应用编排 | `ApplicationModel` | 区分 `rawText` 与 `preparedText`，把后者送入改写和最终输入 | 依赖 ASR、改写、结果工厂 |
| 改写协议 | `RewriteRequestBuilder` | 在既有保守改写指令中增加结构选择和禁止扩写规则 | 不改变传输与响应 schema |
| 语义保护 | `RewriteSemanticPreserver` | 识别明确列表之前的原文总领句；模型遗漏时把原句恢复到编号或项目列表前 | 只依赖 Foundation，不发起第二次模型请求 |
| 结果数据 | `SpeechResultFactory` | 历史 `rawText` 保存完整模型原声；无改写或降级时最终正文使用 `preparedText` | 依赖 `InputHistoryEntry` |

## 4. 协议契约

### 4.1 ASR WebSocket

| 项目 | 契约 |
| --- | --- |
| 参与方 | `RealtimeASRClient` → Qwen3 Realtime ASR |
| 传输 | `wss`，双向 Text Frame |
| 版本与操作 | 沿用 `session.update → session.updated → input_audio_buffer.append* → input_audio_buffer.commit → session.finish → session.finished` |
| 输入 | PCM16、16 kHz、单声道；本次不变 |
| 输出 | `text + stash` partial、`transcript` completed；服务端原值保留在客户端状态 |
| 新增本地处理 | 每次 partial/completed 回调 UI 前执行 `LeadingSpeechFillerSanitizer.sanitize`；最终 `finish()` 仍返回服务端完整原声 |
| 顺序与关联 | 单会话串行状态队列；不新增 correlation 字段 |
| 超时、重试、取消、背压 | 沿用 20 秒完成超时、无自动重试、任务取消、既有音频发送门禁 |
| 错误与兼容 | 清理后为空在应用层映射为 `emptyASRResult`；未知文本原样通过 |
| 幂等 | 对同一字符串重复清理结果相同 |

### 4.2 开头口头词清理规则

`LeadingSpeechFillerSanitizer.sanitize(_:) -> String` 使用 Unicode 字符扫描，不使用语言模型：

1. 去除全文开头空白。
2. 识别一个或多个仅由同一口头词字符 `嗯`、`呃`、`额` 构成的片段。
3. 片段只有在其后为受支持标点/空白或文本结束时才成立；受支持边界为中文及英文逗号、句号、问号、感叹号、顿号、分号、冒号、省略号和空白。
4. 消费该片段及紧邻边界后继续识别下一片段，因此“嗯，呃，正文”得到“正文”。
5. 若下一个字符直接组成其他词，例如“嗯哼”“额头”，整段不匹配并原样保留。
6. 输出去除首尾空白；清理后为空返回空字符串。

本规则不得扫描或删除正文内部词语。

### 4.3 改写 HTTP

| 项目 | 契约 |
| --- | --- |
| 参与方 | `RewriteClient` → Qwen OpenAI 兼容 `/chat/completions` |
| 传输与方向 | HTTPS 请求/响应，单次非流式 |
| 请求 | 既有 `model`、`enable_thinking=false`、`temperature=0`、`response_format=json_object`；`rawText` 改为清理后的 `preparedText` |
| 提示词新增规则 | 有序步骤用连续 `1. `；无序并列用 `- `；多个完整主题空行分段；单一/不明确内容保持单段；原文已有总领句必须原样保留在列表前；仅禁止新增标题、总结、表格和原文没有的引言 |
| 响应 | 继续要求 `rewritten_text`、`removed_tokens`、`grammar_valid`、`grammar_issues`，类型与含义不变 |
| 状态与错误 | HTTP 2xx 后解析；超时、非 2xx、schema 无效继续降级到 `preparedText` |
| 超时、重试、取消 | 20 秒，无自动重试；沿用任务取消 |
| 幂等 | `temperature=0` 提供确定性倾向；测试按结构约束验收，不要求逐字完全相同 |
| 兼容 | 服务端无需升级；旧响应仍可解析；原声模式不发请求 |
| 不适用 | 无分页、订阅、回调、持久连接、事务或服务端迁移 |

### 4.4 总领句语义保护

`RewriteRequestBuilder.parseResponse(_:sourceText:)` 在四字段解析成功后调用 `RewriteSemanticPreserver`：

1. 对有序内容，在清理后的源文本中寻找首个明确项标记，例如“第一点”“第一项”“第一条”“第一个”或“第一步”；对无序内容，仅在模型已输出项目列表时读取原文首个冒号之前的非空文本。
2. 明确列表之前的原文作为总领句；仅清理首尾空白，并允许把句末标点统一为中文冒号。
3. 若改写正文已包含忽略空白和标点后的完整总领句，保持模型结果不变。
4. 若改写正文遗漏总领句但包含编号或项目列表，以原文总领句替换模型在第一项之前生成的内容；有序源文本未得到列表时仍把明确总领句补在正文之前，无序冒号文本未得到项目列表时保持模型结果，避免把普通“键：值”句子误拆分。任何路径都不得删除模型生成的列表项。
5. 从 `removed_tokens` 中移除与已恢复总领句重叠的条目，保证字段反映最终实际删减。

该处理幂等，不修改没有明确“第一…”标记的普通文本，不新增第二次网络请求，也不记录源文本或结果正文。

### 4.5 结果工厂调用

`SpeechResultFactory.make` 增加 `preparedText` 输入：

- `InputHistoryEntry.rawText = trimmed(rawText)`，保留完整模型原声。
- 改写成功且模式为 `.rewrite`：`rewrittenText = rewriteResult.rewrittenText`。
- 原声模式或改写失败：`rewrittenText = trimmed(preparedText)`。
- `preparedText` 为空时不创建历史、不尝试输入。

为兼容既有调用，`preparedText` 可提供默认值并回退到 `rawText`；生产录音路径必须显式传入。

## 5. 数据契约

不新增持久化字段或迁移。`InputHistoryEntry` 语义收紧如下：

| 字段 | 新不变量 |
| --- | --- |
| `rawText` | 外部 ASR 返回的完整最终转写，只去除首尾空白 |
| `rewrittenText` | 用户最终可输入正文；可能来自结构化改写或清理后的原声 |
| `removedTokens` | 只记录改写模型报告的删除项；本地开头清理不伪造模型字段 |

总领句恢复发生在结果进入 `SpeechResultFactory` 之前，因此历史、目标应用输入和语法状态使用同一份语义保护后的 `RewriteResult`。

## 6. 核心流程

```mermaid
sequenceDiagram
    participant MIC as 麦克风
    participant ASR as Qwen3 Realtime ASR
    participant FILTER as 开头口头词清理
    participant UI as 录音浮层
    participant REWRITE as qwen-flash
    participant RESULT as 结果与历史
    participant TARGET as 目标文本框

    MIC->>ASR: PCM16 音频块
    ASR-->>FILTER: partial “嗯。”
    FILTER-->>UI: 空正文
    ASR-->>FILTER: partial “嗯。今天有三件事……”
    FILTER-->>UI: “今天有三件事……”
    MIC->>ASR: commit + session.finish
    ASR-->>FILTER: 完整 final rawText
    FILTER->>FILTER: 生成 preparedText
    alt preparedText 为空
        FILTER-->>UI: 没有识别到文字
    else 轻量改写
        FILTER->>REWRITE: preparedText + 自适应排版规则
        alt HTTP 2xx 且四字段有效
            REWRITE-->>RESULT: 结构化 rewrittenText
            RESULT->>RESULT: 校验并恢复原文总领句
        else 超时、HTTP 或 schema 失败
            REWRITE-->>RESULT: 降级使用 preparedText
        end
        RESULT->>RESULT: rawText 保留完整原声
        RESULT->>TARGET: Accessibility/Unicode 直接输入
    else 原声模式
        FILTER->>RESULT: preparedText
        RESULT->>TARGET: 直接输入，不做模型排版
    end
```

关键验收门禁：UI partial 不出现独立“嗯。”；API 返回结构符合输入关系；结果原声与最终正文语义分离；剪贴板不变；失败降级不恢复被清理的开头口头词。

## 7. 变更点

| 动作 | 位置 | 职责 |
| --- | --- | --- |
| 新增或修改 | `mac-app/Sources/VoiceInputCore/SpeechPipeline.swift` | 清理器、改写指令、结果工厂双文本输入 |
| 修改 | `mac-app/Sources/VoiceInputCore/SpeechPipeline.swift` | 新增总领句识别、恢复和 `removed_tokens` 一致性保护 |
| 修改 | `mac-app/Sources/VoiceInput/SpeechPipelineClients.swift` | partial/completed 回调前清理，保留最终原声 |
| 修改 | `mac-app/Sources/VoiceInput/ApplicationModel.swift` | 构造 `preparedText`，用于改写、降级、QA 预览和完成 |
| 修改 | `mac-app/Tests/VoiceInputCoreTests/main.swift` | 开头边界、提示词与原声保留单元用例 |
| 修改 | `mac-app/Tests/VoiceInputRewriteIntegrationTests/main.swift` | 三类真实结构化改写约束 |
| 修改 | `.env.integration.example`、忽略的 `.env.integration.local` | 增加非敏感结构化测试变量 |
| 修改 | `mac-app/Resources/Info.plist`、`mac-app/scripts/verify-release-app.sh` | 升级到 `0.1.11 (12)` |
| 生成 | `mac-app/dist/VoiceInput.app`、版本化 ZIP、`mac-app/qa/*` | Release 与 UI 证据 |

## 8. 方案权衡

- 不在本地按逗号拆分列表：标点不能表达可靠语义关系，容易破坏用户意思。
- 不只隐藏 UI：改写失败和原声模式仍会把“嗯。”输入目标。
- 不把本地删除项写入 `removedTokens`：该字段继续反映模型改写行为，避免改变历史 schema 语义。

## 9. 验证计划

- 单元：清理器边界与幂等、完整原声/清理正文分离、改写请求包含排版和禁止扩写规则。
- 真实模型：qwen-flash 分别处理带原文总领句的有序、无序、单段固定输入，验证总领句、结构、项目数、顺序、保护词、四字段与无 reasoning。
- 真实 UI：正式安装包通过真实麦克风/ASR 验证开头“嗯。”不显示；结构化结果进入 TextEdit；剪贴板保持。
- 回归发布：全量核心测试、Release 构建、发布脚本、ZIP 完整性、设置页版本、dist/ZIP/安装主二进制 SHA-256。

## 10. 开放决定与批准

- 开放决定：无。
- 状态：已批准。
- 审批人：用户（“执行”）。
- 日期：2026-08-12。
