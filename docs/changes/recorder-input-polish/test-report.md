---
change_id: recorder-input-polish
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 通过（一个补充 UI 检查点证据受限）
updated_at: 2026-08-12
---

# 录音浮层与直接输入测试报告

## 1. 结论

版本 `0.1.10 (11)` 已完成核心测试、Release 构建、发布校验、ZIP 完整性、正式安装和真实 macOS UI/输入边界验收。波形灵敏度、长转写末尾跟随、成功后静默收起、直接输入且不改动剪贴板均通过。

UI-004 的无目标策略、`not_inserted` 日志、剪贴板保持和历史保留已经验证；非激活瞬时错误浮层未能在消失前取得单独截图，因此只把该视觉检查点记为“证据受限”，不以静态代码推断它已完成视觉验收。

## 2. 运行环境

| 项目 | 实际值 |
| --- | --- |
| 日期 | 2026-08-11 至 2026-08-12（Asia/Shanghai） |
| 平台 | Apple Silicon macOS，当前登录图形会话 |
| 应用 | `/Applications/VoiceInput.app` |
| 版本 | `0.1.10 (11)` |
| 构建 | Release，`VoiceInput Local Code Signing` |
| UI 工具 | Computer Use、macOS Accessibility、WindowServer |
| 固定 QA 正文 | 仅使用“直接输入验收文本”等无敏感测试文本 |

## 3. 外部依赖与配置状态

| 依赖 | 用途 | 实际状态 | 配置与敏感性 | 清理结果 |
| --- | --- | --- | --- | --- |
| macOS Accessibility | 向 TextEdit 真实文本区写入 | 可用，真实写入成功 | 无变量；只记录授权结果，不记录用户正文 | TextEdit QA 文档已关闭且未保存 |
| WindowServer / Computer Use | 操作设置页、录音浮层、TextEdit 并截图 | 可用 | 截图只含固定 QA 文本 | QA 窗口已退出 |
| `NSPasteboard.general` | 验证完成前后剪贴板完全不变 | 可用 | 不输出剪贴板正文；只记录 changeCount 与 SHA-256 | 未修改，无需恢复 |
| 隔离 `UserDefaults` | 灵敏度持久化与确定性 QA 目标 | 可用 | 仅 `VoiceInputQA.*` 测试域，无敏感值 | 全部测试域已删除 |
| 云端 ASR / 改写服务 | 本次不改变协议、端点或模型 | 未调用 | 无新增变量、账号、密钥、费用或测试数据 | 不适用 |

## 4. 用例与需求映射

| 用例 | 需求 | 结果 | 实际输出与约束 |
| --- | --- | --- | --- |
| UT-001 | REQ-001 | 通过 | 缺键默认“低”；低/标准/高持久化；同一 RMS 映射有序并限制在 `0...1` |
| UT-002 | REQ-004 | 通过 | 安全字段和无目标均为 `unavailable`；结果不再含手动粘贴/复制成功语义 |
| UI-001 | REQ-001 | 通过 | 设置页显示低/标准/高，默认低；切到高后重启仍为高，随后恢复为低；版本显示 `0.1.10 (11)` |
| UI-002 | REQ-002 | 通过 | 长转写保持单行并跟随末尾；画面可见“最新检查点是末尾可见。”；辅助功能仍可读取完整正文 |
| UI-003 | REQ-003、REQ-004 | 通过 | TextEdit 得到“直接输入验收文本”；成功后无“已输入/已写入”提示；剪贴板执行前后完全一致 |
| UI-004 | REQ-004 | 部分通过 | 无效 QA 目标稳定得到 `unavailable` / `not_inserted`，剪贴板不变且结果留在历史；瞬时错误浮层未单独截到 |
| INT-001 | 全部 | 通过 | Release、发布脚本、ZIP、安装版本和三份主二进制哈希一致 |

## 5. 单元与核心回归

### 5.1 基线

- 命令：`swift run --package-path mac-app -c release VoiceInputCoreTests`
- 结果：`133 passed, 0 failed`，退出状态 `0`，耗时约 `3.00s`。

### 5.2 预期失败

- 在实现前加入新档位、`typed` / `notInserted` 和无目标策略断言。
- 编译按预期失败，缺失符号只指向尚未实现的新契约；未把该结果计作最终通过。

### 5.3 最终回归

- 命令：`swift run --package-path mac-app -c release VoiceInputCoreTests`
- 结果：`138 passed, 0 failed`，退出状态 `0`；实现后首次完整构建约 `8.65s`，最终缓存复跑约 `0.89s`。
- 约束：新增波形映射只影响 UI 电平；原始 PCM 追加和云端协议路径未更改。

## 6. 正式安装包 UI 与系统边界验收

### UI-001 设置、持久化与版本

- 输入：隔离偏好域；默认值、切换“高”、退出并重启、恢复“低”。
- 预期：三档可选，说明“不影响语音识别”，设置持久化，界面版本等于 Bundle。
- 实际：全部符合；单次重启复查约 `1.9s`。

![UI-001 - 音量反馈灵敏度为低](../../../mac-app/qa/recorder-input-polish-settings-20260811.png)

![UI-001 - 设置页版本 0.1.10 (11)](../../../mac-app/qa/recorder-input-polish-version-20260811.png)

### UI-002 长实时转写末尾跟随

- 输入：固定 45 字长转写文本，通过正式安装包的确定性 `--waveform-preview` 入口显示。
- 预期：浮层尺寸不随文本增长；视口跟随末尾；完整正文仍可访问。
- 实际：独立录音浮层为 `450 × 161` 窗口（内容设计尺寸保持不变），末尾检查点可见，辅助功能读取完整文本。

![UI-002 - 长转写末尾可见](../../../mac-app/qa/recorder-input-polish-long-transcript-20260811.png)

### UI-003 直接输入、静默完成与剪贴板保持

- 输入：TextEdit 空白文本区、固定 QA 正文“直接输入验收文本”、显式目标 `com.apple.TextEdit`，模拟延迟 `2500ms`。
- 预期：正文直接进入 TextEdit；成功浮层立即收起；不显示“已输入/已写入”；剪贴板完全不变。
- 实际：TextEdit 辅助功能值为固定 QA 正文；日志为 `target_choice=captured`、`insertion_outcome=inserted`；主界面无成功提示。
- 剪贴板约束：执行前后 `changeCount=84`；SHA-256 均为 `317c7d903df81b0bc21d4a5900c0799b0bdaee62c8c0060578469c3be37036af`。
- 耗时：启动、模拟等待和完成观察合计约 `3.2s`。

![UI-003 - TextEdit 直接输入](../../../mac-app/qa/recorder-input-polish-direct-input-20260811.png)

### UI-004 无目标不复制

- 输入：不存在的目标 `com.invalid.NoEditableTarget`、固定无敏感正文、模拟延迟 `2500ms`。
- 预期：不写入、不复制，结果留在历史并显示可定位错误。
- 实际：日志为 `target_choice=unavailable`、`insertion_outcome=not_inserted`；剪贴板仍为 `changeCount=84` 且 SHA-256 不变；历史页保留固定 QA 结果。
- 异常：非激活错误浮层存在时间短，Computer Use 截图落在浮层收起之后；错误文字视觉检查点证据受限，其余系统边界均通过。

![UI-004 - 无目标结果保留历史](../../../mac-app/qa/recorder-input-polish-no-target-20260811.png)

## 7. 发布、安装与一致性

| 门禁 | 命令/检查 | 退出状态 | 实际结果 |
| --- | --- | --- | --- |
| Release 构建 | `mac-app/scripts/build-app.sh` | `0` | 成功，约 `10.12s` |
| 发布验证 | `mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app` | `0` | 成功；最终复跑约 `0.17s` |
| ZIP 完整性 | `unzip -t mac-app/dist/VoiceInput-0.1.10-arm64-20260811.zip` | `0` | `No errors detected` |
| Bundle 版本 | `plutil` 检查 dist 与 `/Applications` | `0` | 均为 `0.1.10` / `11` |
| 安装一致性 | 三份主二进制 SHA-256 | `0` | 均为 `72ca6f2262e9318cb97df5bc84e58a3bb4bc46091e761c28097109381191805f` |
| ZIP 大小 | `stat` | `0` | `685187 bytes` |

三份二进制指 `mac-app/dist/VoiceInput.app`、ZIP 内 `VoiceInput.app` 和 `/Applications/VoiceInput.app`。正式安装版最终以无 QA 参数的正常进程运行。

## 8. 异常、清理与未覆盖项

- 前两次无目标验收被当前 Codex 可编辑区抢占，因此未计入证据；实现了仅在显式 QA 参数下固定目标的策略后，重新构建并完整重跑最终门禁。
- Computer Use 清空并关闭 TextEdit QA 文档时超时；核对当前唯一窗口仅含固定 QA 文本后，以“不保存”关闭，未触碰用户正文。
- 已删除所有 `VoiceInputQA.RecorderInputPolish*` 隔离偏好域，关闭 QA 进程，并恢复正常 `/Applications/VoiceInput.app` 运行。
- 截图均存在并可渲染，尺寸分别为 `1100×760`、`1100×760`、`900×322`、`586×488`、`1100×760`，不含密钥、音频、用户剪贴板正文或真实转写正文。
- 本次未执行真实麦克风与云端 ASR/改写调用，因为未变更其协议、端点、模型或正文处理边界；与本次变更相关的真实 macOS Accessibility、TextEdit、WindowServer、UserDefaults 和剪贴板边界均已执行。
