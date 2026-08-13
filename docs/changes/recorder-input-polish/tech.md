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

# 录音浮层与直接输入技术设计

## 1. 范围与非目标

修改本地偏好、音量显示归一化、SwiftUI 浮层、完成状态机和 macOS 跨应用写入。ASR PCM、WebSocket、改写 HTTP、历史格式和用户主动复制能力不变。

## 2. 当前系统与分层

- `VoiceInputCore/ProductPreferences.swift` 拥有本地偏好值和 `UserDefaults` 键。
- `VoiceInputCore/Waveform.swift` 把 RMS 映射为 `0...1` 显示值。
- `AudioRecorder` 同时发布显示音量与原始 PCM；只有前者应用灵敏度。
- `RecorderPanel` 渲染固定尺寸浮层，`ApplicationModel` 驱动录音和完成状态。
- `CrossApplicationTextInputClient` 当前为 AX 直写失败后写剪贴板并发送 `Command-V`；本轮移除该路径。

## 3. 架构与依赖

```mermaid
sequenceDiagram
    participant P as ProductPreferencesStore
    participant M as ApplicationModel
    participant R as AudioRecorder
    participant O as RecorderPanel
    participant X as CrossApplicationTextInputClient
    participant T as 外部文本框

    P-->>M: WaveformSensitivity
    M->>R: 开始前设置显示灵敏度
    R-->>M: 归一化显示音量
    M-->>O: 波形样本与增长的实时转写
    O-->>O: 转写变化后滚到末尾
    M->>X: insert(finalText,target)
    alt AX selectedText 可写
        X->>T: AXUIElementSetAttributeValue
        X-->>M: inserted
    else 有授权且目标进程有效
        X->>T: 定向 Unicode 键盘事件
        X-->>M: typed
    else 不可写入
        X-->>M: notInserted
        M-->>O: 失败提示，历史保留
    end
    Note over X,T: 全流程不访问 NSPasteboard
```

## 4. 协议契约

### 4.1 `WaveformSensitivity`

- 枚举：`low`、`standard`、`high`，符合 `CaseIterable`、`Codable`、`Identifiable`、`Sendable`。
- `displayName`：低、标准、高。
- `AudioLevelNormalizer.normalize(rms:sensitivity:)`：有限正数 RMS 转 dB；三档使用不同可视区间并限制在 `0.03...1`；对同一非静音 RMS 必须满足 `low <= standard <= high`。
- `AudioRecorder.onPCMData` 不读取或应用该值。

### 4.2 本地偏好

- 新键：`waveform.sensitivity`。
- 缺键或非法值：`low`。
- 保存 `ProductPreferences` 时与既有键一起写入，不迁移或删除旧键。

### 4.3 跨应用写入

- `CompletionTextInputTargetDecision`：`current`、`captured`、`unavailable`。
- `CrossApplicationTextInsertionOutcome`：`inserted`、`typed`、`notInserted`。
- 当前安全字段直接为 `unavailable`；当前目标缺失时仅回退录音开始时捕获的目标；两者都没有时为 `unavailable`。
- 生产链路保持完成时当前目标优先；仅隔离 QA 入口显式提供 `--qa-target-bundle-id` 时固定使用该目标，目标不存在则为 `unavailable`，避免验收过程误写当前 Codex 输入框。
- `insert` 先尝试 `kAXSelectedTextAttribute`；失败后仅在已获 Accessibility、目标进程存在且未退出时激活目标并发送携带 Unicode 正文的定向键盘事件。
- 不调用 `NSPasteboard.general`。Unicode 事件由目标应用忽略时无法同步确认，按已发送 `typed` 记录；真实 UI 用 TextEdit 验证边界。
- 传输版本、关联 ID、重试、幂等、背压：不适用，本地同步操作每次只执行一次。
- 超时：不另设协议超时；处理只包含本地 AX 与 CGEvent 调用。

### 4.4 完成状态

- `inserted` 或 `typed`：先提交历史和诊断事件，再立即设为 `.idle`，清空浮层临时文字，不调用 `showFeedback`。
- `notInserted`：提交历史后调用失败路径，2 秒内显示可行动说明；不得把失败记为成功。

## 5. 数据与兼容

`ProductPreferences` 新增带默认参数的 `waveformSensitivity` 字段，现有调用方源码兼容。既有偏好域无需迁移；首次读取自动得到 `low`。历史文件、模型配置文件和日志格式不变，只把写入结果日志值从 `pasted/clipboard` 收敛为 `typed/not_inserted`。

## 6. 变更点

| 文件 | 动作与职责 |
| --- | --- |
| `VoiceInputCore/ProductPreferences.swift` | 新增三档枚举、字段、键、默认与持久化 |
| `VoiceInputCore/Waveform.swift` | 支持按档位归一化 |
| `VoiceInputCore/CompletionTextInputTargetPolicy.swift` | 移除剪贴板决策 |
| `VoiceInputCore/CrossApplicationTextInsertion.swift` | 更新结果枚举 |
| `VoiceInput/AudioRecorder.swift` | 只对显示 RMS 应用档位 |
| `VoiceInput/ApplicationModel.swift` | 保存档位、开始录音时下发、完成成功静默收起、失败不复制 |
| `VoiceInput/CrossApplicationTextInputClient.swift` | 移除剪贴板与 `Command-V`，增加定向 Unicode 输入 |
| `VoiceInput/RecorderPanel.swift` | 长文本末尾跟随 |
| `VoiceInput/SettingsView.swift` | 新增三档设置 |
| `VoiceInputCoreTests/main.swift` | 单元回归 |

## 7. 替代方案

- 临时写剪贴板后恢复仍会短暂污染剪贴板并存在竞态，不采用。
- 只支持 AX 直写会降低不暴露 `kAXSelectedTextAttribute` 应用的兼容性，因此保留不使用剪贴板的 Unicode 事件路径。

## 8. 验证计划

- 单元：三档映射顺序、默认与持久化、无剪贴板目标策略和结果语义。
- UI：设置档位、长转写末尾、TextEdit 直接写入、成功浮层消失、剪贴板哨兵保持、设置页版本。
- 发布：核心测试、Release 构建、签名验证、版本化 ZIP、ZIP 展开、安装包与 `dist` SHA-256 一致。

## 9. 批准

- 开放决定：无。
- 状态：已批准
- 审批人：用户
- 日期：2026-08-11
