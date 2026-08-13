---
change_id: recorder-input-polish
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 已批准
updated_at: 2026-08-11
---

# 录音浮层与直接输入测试设计

## 1. 范围与环境

覆盖波形偏好、显示映射、目标策略、设置 UI、长实时转写、TextEdit 真实跨应用输入、成功态收起、剪贴板不变和发布一致性。使用 Apple Silicon macOS 图形会话、正式签名安装包、隔离 `VoiceInputQA.*` 偏好域和不含用户正文的固定 QA 文本；不调用麦克风或云端模型。

## 2. 追踪矩阵

| 需求 | 风险 | 用例 |
| --- | --- | --- |
| REQ-001 | 档位无效、未持久化或误改 ASR 音频 | UT-001、UI-001 |
| REQ-002 | 长文本仍停留开头或撑大浮层 | UI-002 |
| REQ-003 | 成功后仍显示“已输入”或 Toast | UI-003 |
| REQ-004 | 正文进入剪贴板、无目标仍误报成功 | UT-002、UI-003、UI-004 |

## 3. 外部依赖矩阵

| 依赖 | 用途 | 环境/端点 | 权限/变量 | 敏感性 | 状态 | 副作用与清理 | 用例 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| macOS Accessibility | 捕获并写入 TextEdit | 当前本机正式签名 `/Applications/VoiceInput.app` | 系统“辅助功能”授权；无变量 | 非敏感权限状态 | 执行前动态确认；缺失则阻塞 | 关闭 QA 进程与 TextEdit 文档 | UI-003、UI-004 |
| WindowServer 与 Computer Use | 可见 UI 操作和截图 | 当前登录图形会话 | 无变量 | 截图不得含用户正文或密钥 | 已具备工具；执行时确认窗口可用 | 关闭 QA 窗口 | UI-001 至 UI-004 |
| `NSPasteboard.general` | 验证既有内容未变 | 当前用户会话 | 无权限、无变量 | 使用固定无敏感哨兵 | 已确认可本地访问 | 测试后恢复执行前快照 | UI-003、UI-004 |
| `UserDefaults` | 灵敏度持久化 | 隔离 `VoiceInputQA.<UUID>` | `--qa-defaults-suite`；无敏感值 | 非敏感 | 已确认既有测试入口 | 删除隔离域 | UT-001、UI-001 |

确认清单：不需要云端端点、账号、测试数据、密钥、费用或配额；Accessibility 权限和 WindowServer 可用性只能在安装新构建后真实确认，若缺失按“阻塞”记录，不以 Mock 替代。

## 4. 单元用例

### UT-001 三档显示映射与偏好持久化

- 目标：验证缺键默认低、合法档位往返、同一 RMS 的低/标准/高映射非递减，输出限制在 `0...1`。
- 边界：`VoiceInputCore` 与隔离 `UserDefaults`。
- 自动化：`swift run --package-path mac-app -c release VoiceInputCoreTests`。

### UT-002 无剪贴板目标策略

- 目标：验证安全字段和无当前/捕获目标都返回 `unavailable`，结果类型不再提供手动粘贴成功语义。
- 边界：纯策略与结果枚举。
- 自动化：同 UT-001。

## 5. UI 与系统集成用例

### UI-001 设置灵敏度与版本

- 启动：正式安装包，隔离偏好域。
- 操作：打开设置，检查默认“低”，切到“高”，重启同一隔离域后复查；打开“系统”区域检查版本。
- 检查点：三档可见、说明明确不影响识别、重启后保持、界面版本与 Bundle 一致。
- 证据：`mac-app/qa/recorder-input-polish-settings-20260811.png`，在 `test-report.md` 对应用例内联。

### UI-002 长实时转写跟随末尾

- 启动：正式安装包使用 `--waveform-preview --qa-live-transcript '这是一段用于检查长实时转写自动跟随末尾的固定无敏感验收文本，最新检查点是末尾可见。' --qa-defaults-suite VoiceInputQA.<UUID>`。
- 操作：观察独立录音浮层及 Accessibility 文本值。
- 检查点：外框保持 `410 × 89`；屏幕可见“最新检查点是末尾可见。”；完整正文可由辅助功能读取。
- 证据：`mac-app/qa/recorder-input-polish-long-transcript-20260811.png`，报告内联。

### UI-003 TextEdit 直接输入、静默完成与剪贴板保持

- 前置：TextEdit 空白普通文本区，剪贴板写入固定哨兵并记录类型与 SHA-256；正式安装包具备 Accessibility。
- 启动：`--qa-simulated-input '直接输入验收文本' --qa-target-bundle-id com.apple.TextEdit --qa-simulation-delay-ms 4000 --qa-defaults-suite VoiceInputQA.<UUID>`；显式 QA 目标必须固定选择 TextEdit，不受完成时前台应用影响。
- 检查点：TextEdit 正文出现固定文本；完成后独立浮层消失；主界面无“已输入/已写入” Toast；剪贴板类型和 SHA-256 与执行前相同；日志不含正文且结果为 `inserted` 或 `typed`。
- 证据：`mac-app/qa/recorder-input-polish-direct-input-20260811.png`，报告内联。

### UI-004 无目标不复制

- 前置：关闭可编辑外部目标，剪贴板写入另一固定哨兵。
- 操作：使用不存在的 `--qa-target-bundle-id com.invalid.NoEditableTarget` 运行确定性模拟完成，确保隔离 QA 目标决策为 `unavailable`。
- 检查点：显示“未找到可输入的文本框，结果已保留在历史中”；剪贴板类型和 SHA-256 不变；历史存在结果；不得出现“结果已复制”。
- 证据：若可稳定构造无目标，保存 `mac-app/qa/recorder-input-polish-no-target-20260811.png` 并内联；若系统始终存在目标则记录阻塞原因。

## 6. 发布验收

- 核心测试退出 `0`。
- `mac-app/scripts/build-app.sh`、`mac-app/scripts/verify-release-app.sh` 退出 `0`。
- ZIP 文件名版本与 `Info.plist`、设置页一致；`unzip -t` 通过。
- `dist`、ZIP 展开和 `/Applications` 主二进制 SHA-256 完全一致。

## 7. 固件、清理与证据

- 所有 QA 正文和剪贴板哨兵均为固定无敏感文本；报告只记录 SHA-256，不记录用户剪贴板原内容。
- 结束后终止 QA 进程、关闭 TextEdit 测试文档、删除 `VoiceInputQA.*` 偏好域并恢复执行前剪贴板快照。
- `test-report.md` 必须记录命令、退出状态、单项与总耗时、实际结果、异常、清理和所有截图的相对 Markdown 图片。

## 8. 批准

- 状态：已批准
- 审批人：用户
- 日期：2026-08-11
