---
change_id: asr-filler-structured-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 阻塞
updated_at: 2026-08-12
---

# 开头口头词过滤与自适应排版测试报告

## 1. 结论

此前 REQ-001、REQ-002、REQ-003 已以 `VoiceInput 0.1.11 (12)` 交付。当前总领句回归修复的核心与真实 qwen-flash 验证已通过，但 `0.1.12 (13)` Release 因登录钥匙串锁定而阻塞，尚未替换 dist 或 `/Applications` 中的 `0.1.11 (12)`，不得把旧安装包视为本次交付。

真实模型与系统输入按边界分层验收：API-004 验证真实 qwen-flash 的结构化改写，UI-006 验证正式安装包把同类多行纯文本直接输入真实 TextEdit；没有把 QA 注入伪装成模型调用。

## 2. 运行环境与外部配置

| 项目 | 状态 |
| --- | --- |
| 平台 | Apple Silicon macOS，当前登录图形会话 |
| 基线版本 | `0.1.10 (11)` |
| 交付版本 | `0.1.11 (12)` |
| ASR | `qwen3-asr-flash-realtime`，API Key 已配置（值不记录） |
| 改写 | `qwen-flash`，`https://dashscope.aliyuncs.com/compatible-mode/v1`，API Key 已配置（值不记录） |
| 本地夹具 | `.env.integration.local` 已存在且被忽略；六个结构化排版变量均已配置为固定非敏感 QA 数据；值不记录 |
| UI 边界 | 麦克风、扬声器回采、Accessibility、TextEdit、WindowServer、剪贴板均已实际使用 |

结构化排版变量：`VOICEINPUT_FORMAT_ORDERED_TEXT/TOKENS/LEAD_IN`、`VOICEINPUT_FORMAT_UNORDERED_TEXT/TOKENS/LEAD_IN`、`VOICEINPUT_FORMAT_SINGLE_TEXT/TOKENS`。密钥、音频、原始转写、模型请求正文和响应正文均未写入报告、日志或截图。

## 3. 需求与用例映射

| 需求 | 用例 | 结果 |
| --- | --- | --- |
| REQ-001 开头口头词清理 | UT-042、UT-044、UI-005 | 通过 |
| REQ-002 内容感知排版 | UT-043、API-004、UI-006 | 通过 |
| REQ-003 语义与兼容保护 | UT-043、UT-044、API-004、UI-006 | 通过 |

## 4. 执行记录

### 4.1 基线核心回归

- 命令：`swift run --package-path mac-app -c release VoiceInputCoreTests`
- 结果：`138 通过，0 失败`，退出状态 `0`，总耗时 `0.99s`。

### 4.2 基线真实改写

- 命令：`swift run --package-path mac-app -c release VoiceInputRewriteIntegrationTests -- --config <本机配置> --env .env.integration.local --expected-model qwen-flash`
- 脱敏输入：`model=qwen-flash`、DashScope `/chat/completions`、`chars=16`、`protected=5`。
- 预期：HTTP 2xx、四字段 JSON、无 reasoning、保护词全部保留。
- 实际：HTTP `200`；生产解析、`enable_thinking=false`、四字段、无 reasoning、保护词 `5/5` 全部通过。
- 耗时：网络用例 `640ms`；含构建总耗时 `4.11s`；退出状态 `0`。
- 清理：请求无持久副作用，无需远端清理；未输出密钥、原始正文或改写正文。

### 4.3 预期失败

- 在生产实现前加入 UT-042、UT-043、UT-044。
- 命令：`swift run --package-path mac-app -c release VoiceInputCoreTests`。
- 实际：编译按预期失败；错误仅为缺少 `LeadingSpeechFillerSanitizer` 与 `SpeechResultFactory.make(... preparedText:)`，证明新行为尚未由旧实现提供。
- 结果用途：只作为测试先行证据，不计入最终通过数。

### 4.4 最终核心回归

- 命令：`swift run --package-path mac-app -c release VoiceInputCoreTests`。
- 预期：新增用例及全部既有用例通过，退出状态 `0`。
- 实际：`148 通过，0 失败`，退出状态 `0`；新增边界、幂等、排版指令、原声保留与清理正文用例全部通过。
- 最终新鲜运行耗时：`0.54s`。

### 4.5 API-004 真实 qwen-flash 自适应排版

- 命令：`swift run --package-path mac-app -c release VoiceInputRewriteIntegrationTests -- --config <本机配置> --env .env.integration.local --expected-model qwen-flash --formatting-cases`。
- 有序输入：`chars=86`、`protected=5`；HTTP `200`；连续三项编号、四字段、保护词与顺序通过；最终运行 `783ms`。
- 无序输入：`chars=62`、`protected=4`；HTTP `200`；三项 `- ` 列表、无数字编号、四字段、保护词与顺序通过；最终运行 `747ms`。
- 单段输入：`chars=40`、`protected=4`；HTTP `200`；无换行和列表前缀、四字段、保护词与顺序通过；最终运行 `704ms`。
- 总结果：三类通过，模型请求累计 `2243ms`，完整命令 `5.76s`，退出状态 `0`。
- 约束与清理：未输出密钥、原始正文、改写正文或 reasoning；请求无持久副作用，无需远端清理。

### 4.6 UI-005 正式安装包真实 ASR

- 应用：`/Applications/VoiceInput.app`，版本 `0.1.11 (12)`。
- 输入：macOS `say` 播放固定非敏感 QA 语句，语句以独立“嗯。”开始；VoiceInput 通过真实麦克风和 Qwen3 Realtime ASR 接收。
- 预期：首批只有口头词时正文为空，后续 partial 从实际正文开始；日志不得包含正文。
- 实际：日志记录 `session.starting → recording.started → websocket.opened → session.created → session.updated`；约 `0.65s` 后出现 `partial chars=1`、随后 `chars=2`，后续增长至 `chars=18`。浮层只显示清理后的正文，未显示开头“嗯。”；日志仅含字符数和状态。截图后按 Esc 取消，会话回到空闲，未保存音频或测试历史。
- 结果：通过。

![UI-005 - 真实 ASR 开头口头词已清理](../../../mac-app/qa/asr-filler-live-20260812.png)

### 4.7 UI-006 TextEdit 直接输入与剪贴板保持

- 分层说明：API-004 已验证真实模型输出；本用例以隔离偏好域和固定三行编号纯文本启动正式安装包，仅验证多行纯文本到 macOS 目标应用的直接输入边界。
- 目标：TextEdit 普通文本区；使用 `--qa-target-bundle-id com.apple.TextEdit`，不修改用户偏好或用户文档。
- 预期：TextEdit 得到连续三行编号文本；无“已输入/已写入”提示；剪贴板 changeCount 与内容 SHA-256 均不变。
- 实际：TextEdit Accessibility 值为三行连续编号文本；VoiceInput 日志为 `qa_simulation.started → completed → input.completed`，`insertion_outcome=inserted`、`persisted=false`、`used_fallback=false`；界面无成功提示。
- 剪贴板：执行前后 `changeCount=86`；内容 SHA-256 均为 `fc265cf6cc3d01158c384160f916db3a6ff2bcd1f9f85ed1ec7c68a7377a17bb`，正文未读取到报告。
- 耗时：模拟输入等待 `1800ms`；结果通过。
- 清理：清空并关闭未保存的 TextEdit QA 文档，删除隔离偏好域，退出 QA 进程；测试记录 `persisted=false`，正常应用已无 QA 参数重新启动。
- 异常：初次窗口定位因本轮 QA 产生两个空白 TextEdit 窗口而超时；确认均无用户正文后结束 TextEdit 并以单窗口重跑，通过。未删除用户文件。

![UI-006 - 结构化纯文本直接输入 TextEdit](../../../mac-app/qa/structured-rewrite-textedit-20260812.png)

### 4.8 Release、安装与版本一致性

- 版本修改：`CFBundleShortVersionString=0.1.11`、`CFBundleVersion=12`；发布验证脚本期望值同步更新。
- Release：`mac-app/scripts/build-app.sh` 成功，使用 `VoiceInput Local Code Signing` 完成本地签名；成功构建耗时约 `1.26s`。
- 发布验证：`mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app` 最终新鲜运行通过，退出状态 `0`，耗时 `0.10s`。
- ZIP：`mac-app/dist/VoiceInput-0.1.11-arm64-20260812.zip`，大小 `687211 bytes`；`unzip -t` 通过，退出状态 `0`。
- 安装：同一 Release 已安装到 `/Applications/VoiceInput.app`。
- 主二进制 SHA-256：dist、ZIP 展开内容和 `/Applications` 三者均为 `7daa9bafdf165aeb25f477e339d64b32a34572ad5cb98d88b8d684bc391a2b21`。
- 界面：正式安装包设置页只读显示“应用版本 0.1.11，构建 12”，与两份 `Info.plist`、脚本期望值及 ZIP 文件名一致。

![INT-001 - 设置页版本 0.1.11 (12)](../../../mac-app/qa/asr-structured-version-20260812.png)

### 4.9 构建异常与处置

功能代码成功签名构建后，曾为尝试自动触发物理 Fn 结束录音加入一个仅 QA 使用的临时 hook；该 hook 的两次冗余重建因登录钥匙串已锁定而在 `codesign` 阶段返回 `errSecInternalComponent`。该实验 hook 及其测试随后已完整撤回，最终源码与此前成功签名的功能构建一致；失败产物未用于交付，残留 `.VoiceInput.app.tmp` 已移入废纸篓，可恢复。最终交付包已重新通过发布脚本、ZIP、安装、版本和 SHA-256 门禁。

## 5. 约束、清理与未覆盖项

- 隐私：日志、报告和命令证据未包含 API Key、Authorization、音频、用户正文、真实模型输入或输出正文。
- 远端清理：ASR 会话已取消；改写请求无持久副作用，无需远端清理。
- 本地清理：测试 TTS 已停止、TextEdit QA 文档已关闭、隔离偏好域已删除、失败临时包已移入废纸篓；正式安装包保留并运行。
- 证据检查：三张证据均存在且为真实 PNG；相对路径可解析。
- 未覆盖：Computer Use 无法产生独立物理 Fn 键事件，因此没有把“真实录音结束 → 同一会话改写 → TextEdit 输入”做成单条自动化链路。已按批准的测试设计分别以 UI-005 覆盖真实录音/ASR，以 API-004 覆盖真实模型，以 UI-006 覆盖正式安装包/TextEdit/剪贴板，三个真实边界均通过。

## 6. `0.1.11 (12)` 原交付判定

所有批准用例和发布门禁通过；交付状态为“通过”。

## 7. 总领句回归修复（执行中）

### 7.1 缺陷基线

- 用户证据：原声中的总领句被 qwen-flash 省略，三个列表项仍存在；历史页面原样展示 `rewritten_text`，不是 UI 二次裁剪。
- 核心基线：`148 通过，0 失败`，退出状态 `0`，耗时 `1.17s`。
- 真实模型旧验收：有序、无序、单段三类均为 HTTP `200` 并被旧规则判定通过；总耗时 `4.26s`。
- 结论：旧验收只覆盖列表项、少量保护词和三行结构，没有覆盖第一项之前的原文总领句。

### 7.2 预期失败

- 新增 UT-045 后执行核心测试，编译按预期失败。
- 失败只来自缺少 `RewriteSemanticPreserver` 和 `RewriteRequestBuilder.parseResponse(_:sourceText:)`，证明旧生产代码没有总领句保护。

### 7.3 实现与核心回归

- 提示词明确：原文已有总领句必须保留；“禁止引言”只禁止凭空新增，不允许删除原文的目的、动作、范围、对象、数量和条件。
- 生产解析增加确定性保护：识别编号与项目列表的原文总领句；模型遗漏、自拟标题或输出行内编号时恢复原句并规范为多行；普通无列表文本保持不变。
- UT-045 覆盖遗漏、自拟标题、行内编号、无序项目、幂等、普通文本和生产解析路径。
- 最终核心命令：`swift run --package-path mac-app -c release VoiceInputCoreTests`。
- 实际：`156 通过，0 失败`，退出状态 `0`，完整命令耗时 `6.87s`。

### 7.4 API-004 真实 qwen-flash 回归

- 命令：`swift run --package-path mac-app -c release VoiceInputRewriteIntegrationTests -- --config <本机配置> --env .env.integration.local --expected-model qwen-flash --formatting-cases`。
- 有序：HTTP `200`；总领句、空行、连续三项编号、四字段、保护词和顺序通过；生产语义保护介入；模型耗时 `1401ms`。
- 无序：HTTP `200`；总领句、空行、三项项目列表、四字段、保护词和顺序通过；生产语义保护介入；模型耗时 `1203ms`。
- 单段：HTTP `200`；无列表化、四字段、保护词和顺序通过；语义保护未介入；模型耗时 `1343ms`。
- 总结果：三类通过，模型累计 `3954ms`，完整命令 `6.69s`，退出状态 `0`。
- 调试过程：首次新门禁发现有序结果保留总领句和 `1/2/3` 但全部位于一行；补充行内编号规范后，有序通过并暴露无序旧断言错误地拒绝“总领句＋三项项目”。修正生产保护与测试契约后最终三类全部通过；没有降低保护词、顺序或结构断言。
- 隐私与清理：输出只含字符数、保护词数量、结构布尔值、语义保护布尔值、HTTP 状态和耗时；无服务端持久副作用。

### 7.5 Release 阻塞

- 目标版本：`0.1.12 (13)`；源 `Info.plist` 与发布验证脚本已同步。
- 命令：`mac-app/scripts/build-app.sh`。
- 编译与链接：成功；本地签名身份解析为 `VoiceInput Local Code Signing`。
- 签名：失败，`codesign` 返回 `errSecInternalComponent`；预检显示登录钥匙串为锁定或不可用。
- 处置：失败的 `.VoiceInput.app.tmp` 已移入废纸篓，可恢复；`mac-app/dist/VoiceInput.app` 和 `/Applications/VoiceInput.app` 均仍为未被覆盖的 `0.1.11 (12)`。
- 阻塞解除条件：用户在当前图形会话解锁登录钥匙串后，重新执行 Release、验证、ZIP、安装、UI 版本截图和三份 SHA-256 门禁。
