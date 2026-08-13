---
change_id: exit-settings-daily-character-stats
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 部分通过（跨应用物理 Esc 待确认）
updated_at: 2026-08-13
---

# Esc 取消、设置可读性与每日字符统计测试报告

## 1. 结论

用户澄清后，REQ-001 已从“菜单栏退出应用”改正为“录音对话过程中按 `Esc` 取消”，并新增“录音浮层提示不重复”。修正版已安装为正式包 `0.1.15 (16)`：录音生命周期内同时安装本地与全局 Esc 监听，取消复用原有 `cancelRecording()`；浮层现在只显示一次“再按 Fn 结束 · Esc 取消”和一次计时。

已经通过的门禁：

- 核心测试 `179 通过，0 失败`，其中 UT-048 覆盖录音态、非录音态、其他键和重复 Esc。
- 0.1.14 旧包基线真实复现：Finder 为前台时发送 Esc 后，录音仍从 `00:07` 继续到 `00:29`；浮层控制提示和计时均重复。
- 0.1.15 正式包的非激活录音浮层中，VoiceInput 目标 Esc 会显示“已取消”，约一秒后隐藏；当日统计保持 `27 字`，没有该轮 `input.completed`。
- 新浮层标题为“正在听”，正文为“请开始说话”，底栏只出现一次控制提示和一次计时；辅助功能提示仍包含 Esc 操作。
- 设置字号、每日字符统计、真实 DashScope 回归、Release 构建、稳定签名、ZIP、安装、版本和 SHA-256 门禁通过。

最终仍保留一个真实交互门禁：Computer Use 文档明确说明 `press_key` 只作用于指定 App，不能触发全局快捷键。它向 Finder 发送的合成 Esc 无法作为 VoiceInput 全局事件监听的验收证据。因此“Finder 等其他应用在前台时，用户物理按 Esc”必须由用户手工按键确认，不能用本地 Esc、单元测试或代码检查代替。

## 2. 运行环境

| 项目 | 实际值 |
| --- | --- |
| 日期与时区 | 2026-08-13，Asia/Shanghai |
| 平台 | macOS，Apple Silicon，当前已登录图形会话 |
| 工作区 | `/Users/panghu/work/voice-input` |
| 旧包基线 | `/Applications/VoiceInput.app` 当时为 `0.1.14 (15)` |
| 当前 dist / 安装 / 界面版本 | `0.1.15 (16)` |
| 正式签名身份 | `VoiceInput Local Code Signing` |
| ZIP | `mac-app/dist/VoiceInput-0.1.15-arm64-20260813.zip`，765694 bytes |
| UI 工具 | Computer Use；可操作 VoiceInput、Finder 和键盘，但不能触发全局快捷键 |
| 真实外部边界 | macOS 麦克风 / Accessibility / AppKit 键盘事件；Qwen Realtime ASR；`qwen-flash` 改写 |

## 3. 外部依赖与配置状态

| 依赖 | 环境与配置 | 敏感性 / 约束 | 实际结果 | 清理 |
| --- | --- | --- | --- | --- |
| macOS AppKit / 键盘事件 | 正式安装包；录音态本地与全局 `.keyDown` 监听 | 不修改 TCC；全局观察依赖现有辅助功能授权 | 本地 / VoiceInput 目标 Esc 通过；物理跨应用 Esc 待用户确认 | 离开录音态即移除监听 |
| macOS 麦克风 / Realtime ASR | 当前麦克风可用；既有 WSS 配置 | 音频与转写正文不进入报告或截图 | 真实录音成功启动；Esc 取消后无完成结果 | ASR 与录音资源已取消 |
| macOS SwiftUI / Accessibility | 正式安装包录音浮层、主页、设置页 | API Key 仅掩码；证据不得保留正文 | 浮层去重、取消反馈、统计与版本可读 | 未修改设置、权限或登录项 |
| 本地文件系统 | 统计 JSON 与历史文件 | 统计只含日期和数量；目录 / 文件 `0700` / `0600` | 取消前后主页均为 `27 字`；无该轮完成事件 | 生产聚合按交付要求保留 |
| DashScope 改写 | 本地模型配置与 `.env.integration.local` | 只记录变量名和长度，不输出 Key 或正文 | 三类格式化用例均 HTTP 200 | 无持久副作用 |
| Bundle / 签名 | dist、ZIP、`/Applications` | 稳定身份，不使用 ad-hoc | 版本、签名和主程序 SHA 一致 | 旧 0.1.14 有可恢复备份 |

本次没有缺失的端点、变量、测试账号、权限或清理规则。真实改写读取既有 `VOICEINPUT_INTEGRATION_TEXT`、`VOICEINPUT_INTEGRATION_PROTECTED_TOKENS` 及格式化变量，未记录任何变量值。

## 4. 自动化、真实服务与发布门禁

| 项目 | 命令 / 输入 | 实际输出 | 耗时 / 退出 | 结果 |
| --- | --- | --- | --- | --- |
| 本轮变更前基线 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | `175 通过，0 失败` | `0.98s` / `0` | 通过 |
| UT-048 实现前 | 加入 Esc 策略断言后运行同一命令 | `cannot find 'RecordingEscapeCancellationPolicy' in scope` | `1.35s` / `1` | 按预期失败 |
| UT-048 实现后 | 同一命令 | `179 通过，0 失败` | `10.29s` / `0`，含并发构建等待 | 通过 |
| 最终新鲜核心回归 | 同一命令 | `179 通过，0 失败` | `1.06s` / `0` | 通过 |
| VoiceInput Release 编译 | `swift build --package-path mac-app -c release --product VoiceInput` | 构建与链接成功 | `17.60s` / `0`，含 SwiftPM 等待 | 通过 |
| API-002 真实改写回归 | `VoiceInputRewriteIntegrationTests --expected-model qwen-flash --formatting-cases` | ordered / unordered / single 均 HTTP 200，语义保护与结构通过 | 请求 `948ms / 712ms / 702ms`，命令 `5.64s` / `0` | 通过 |
| 最终 Release App | `./mac-app/scripts/build-app.sh` | 稳定签名并生成 dist App | `1.49s` / `0` | 通过 |
| dist / 安装包验证 | `verify-release-app.sh` 分别验证两份 App | 版本、图标、稳定签名与 plist 均通过 | 各 `<1s` / `0` | 通过 |
| 签名策略 | `./mac-app/scripts/test-signing-policy.sh` | UT-037 通过 | `<1s` / `0` | 通过 |
| ZIP 完整性 | `unzip -t mac-app/dist/VoiceInput-0.1.15-arm64-20260813.zip` | `No errors detected` | `<1s` / `0` | 通过 |

最终自动化、云端回归、构建与发布命令累计约 `10s`（不计 SwiftPM 并发等待）；本轮 Computer Use 交互约 `6 分钟`，包含旧包失败复现、录音、取消、等待浮层隐藏、主页与版本检查。

### 发布一致性

| 工件 | 版本 | SHA-256 |
| --- | --- | --- |
| `mac-app/dist/VoiceInput.app/Contents/MacOS/VoiceInput` | `0.1.15 (16)` | `7a23c731c0ccfd17e202925a69728c904de047f818e49735dd5962fa0ea26932` |
| `/Applications/VoiceInput.app/Contents/MacOS/VoiceInput` | `0.1.15 (16)` | `7a23c731c0ccfd17e202925a69728c904de047f818e49735dd5962fa0ea26932` |
| `mac-app/dist/VoiceInput-0.1.15-arm64-20260813.zip` | 内含同一正式 App | `d56b773c3b00c82c926e8bea019c5070d71dcf88d17e069d3519a0e8601e32d2` |

## 5. 用例结果

### UT-048 Esc 取消资格

| 项目 | 结果 |
| --- | --- |
| 输入 | 录音 / 非录音、键码 `53` / `36`、首次 / 重复事件 |
| 预期 | 仅录音态首次 Escape 返回取消 |
| 实际 | 四组断言均通过；完整核心回归 `179 通过，0 失败` |
| 状态 | 通过 |

### UI-001 跨应用 Esc 取消

| 项目 | 结果 |
| --- | --- |
| 旧包基线 | 0.1.14 录音浮层在 `00:07` 时把 Finder 置于前台并发送 Esc；浮层继续录音到 `00:29` |
| 新包 VoiceInput 目标 | 0.1.15 非激活浮层接收 Esc 后立即显示“已取消 / 没有写入内容”，约一秒后隐藏；App 保持运行 |
| 资源与副作用 | 日志记录一次 `recording.cancelled`，该轮之后没有 `input.completed`；主页保持 `27 字` |
| 跨应用物理键 | Computer Use 不能触发全局快捷键，Finder 目标合成 Esc 不能作为全局监听通过证据 |
| 状态 | **部分通过：等待用户物理按 Esc 确认** |

![UI-001 - 0.1.14 旧包 Esc 复现前的录音与重复提示](../../../mac-app/qa/esc-cancel-before-0.1.14-20260813.jpg)

![UI-001 - 0.1.15 Esc 后显示已取消](../../../mac-app/qa/esc-cancel-feedback-0.1.15-20260813.jpg)

![UI-001 - 取消后主页统计仍为 27 字](../../../mac-app/qa/esc-cancel-home-unchanged-0.1.15-20260813.jpg)

### UI-002 录音浮层文案与计时去重

| 项目 | 结果 |
| --- | --- |
| 输入 | 0.1.15 正式包开始录音，不提供语音，关闭主窗口显示完整非激活浮层 |
| 预期 | “正在听”不拼接计时；“请开始说话”；控制提示与 `mm:ss` 各出现一次 |
| 实际 | 截图与辅助功能树一致；AX 为 `Description: 正在听`、`Help: 再按 Fn 结束 · Esc 取消` |
| 状态 | 通过 |

![UI-002 - 0.1.15 浮层控制提示与计时各只显示一次](../../../mac-app/qa/esc-cancel-overlay-0.1.15-20260813.jpg)

### UI-003 非录音 Esc 与生命周期回归

| 项目 | 结果 |
| --- | --- |
| 输入 | Esc 取消后等待浮层回到 idle；重新读取正式 App；执行发布安装与重启 |
| 预期 | 监听随录音结束移除；待机无取消反馈；App 可继续运行和重新打开 |
| 实际 | 取消反馈后浮层隐藏，主页重新打开正常且统计不变；最终安装包可正常打开 |
| 状态 | 通过；全局物理按键覆盖继承 UI-001 的待确认项 |

### UI-004 设置页字号与溢出

| 项目 | 结果 |
| --- | --- |
| 输入 | 五个设置分类与约 `980 × 700` 窄窗口 |
| 实际 | 正文 `body`、辅助说明 `callout`、元数据 `footnote`；无 `.caption2` 正文、裁切、重叠或水平溢出 |
| 状态 | 通过；本轮 Esc 修复未改设置代码 |

![UI-004 - 模型设置的正文与辅助说明字号](../../../mac-app/qa/settings-readable-model-20260813.png)

![UI-004 - 录音与输入设置的可读性](../../../mac-app/qa/settings-readable-input-20260813.png)

![UI-004 - 窄窗口无横向溢出](../../../mac-app/qa/settings-readable-narrow-20260813.png)

### UI-005 今日统计、真实语音与取消

| 项目 | 结果 |
| --- | --- |
| 已有真实完成证据 | 0.1.14 通过真实麦克风、Realtime ASR 与改写把当日值从 `0 字` 增至 `9 字`，重启保持 |
| 本轮取消证据 | 用户继续使用后本轮初值为 `27 字`；0.1.15 开始真实录音并取消后仍为 `27 字` |
| 文件约束 | JSON 只含 `version` 与 `dailyTotals`，目录 `0700`、文件 `0600` |
| 状态 | 通过 |

![UI-005 - 首次真实统计零值](../../../mac-app/qa/daily-stats-home-zero-20260813.png)

![UI-005 - 一次真实完成后增加到 9 字](../../../mac-app/qa/daily-stats-home-positive-20260813.png)

![UI-005 - 本轮 Esc 取消后保持 27 字](../../../mac-app/qa/esc-cancel-home-unchanged-0.1.15-20260813.jpg)

### UI-006 Release 版本与安装一致性

| 项目 | 结果 |
| --- | --- |
| 输入 | `Info.plist`、验证脚本、dist、ZIP、`/Applications` 和正式界面 |
| 实际 | 全部为 `0.1.15 (16)`；ZIP 无错误；dist 与安装主程序 SHA-256 相同；界面辅助标签为“应用版本 0.1.15，构建 16” |
| 状态 | 通过 |

![UI-006 - 正式安装包显示 0.1.15 (16)](../../../mac-app/qa/settings-readable-about-version-0.1.15-20260813.jpg)

## 6. 需求覆盖

| 需求 | 任务 | 测试 | 结论 |
| --- | --- | --- | --- |
| REQ-001 Esc 取消与浮层去重 | SHARED-002、BE-003、FE-003、TEST-003、INT-002 | UT-048、UI-001、UI-002、UI-003 | 实现、自动化、本地 Esc 与视觉通过；物理跨应用 Esc 待确认 |
| REQ-002 设置可读性 | FE-002、TEST-002、INT-002 | UI-004、UI-006 | 通过 |
| REQ-003 每日字符计数 | SHARED-001、BE-001、BE-002、FE-001、TEST-001 | UT-046、UT-047、API-001、API-002、UI-005 | 通过 |
| REQ-004 持久化与隐私 | BE-001、BE-002、TEST-001、INT-002 | UT-047、API-001、API-002、UI-005、UI-006 | 通过 |

## 7. 异常、清理、未覆盖与下一步

- 最终阻塞：请用户在当前已安装的 `0.1.15 (16)` 开始录音，把 Finder 或任意普通应用置于前台，然后物理按一次 `Esc`。验收信号是浮层显示“已取消”后消失、VoiceInput 本身不退出、主页统计保持不变。
- Computer Use 限制：其 `press_key` 明确不能调用全局快捷键；向 Finder 发送合成 Esc 后 VoiceInput 仍录音，不据此判定新实现失败，也不能判定通过。
- 旧包备份：`0.1.14 (15)` 已备份到 `/Users/panghu/.Trash/VoiceInput-0.1.14-15-pre-0.1.15-20260813.app` 并通过签名验证，可恢复。
- 清理：本轮录音与 ASR 已取消；未产生本轮历史或统计；模型配置、API Key、TCC、登录项和历史开关未修改；正式统计文件与版本化 ZIP 按交付要求保留。
- 未覆盖：未等待真实跨午夜做 UI 观察；跨日由固定时区与真实文件测试覆盖。全局 Esc 事件不会被 VoiceInput 吞掉，当前前台应用仍可能同时收到该 Esc，这是批准设计中的明确边界。
