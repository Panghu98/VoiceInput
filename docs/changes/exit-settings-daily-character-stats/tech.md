---
change_id: exit-settings-daily-character-stats
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 已批准
updated_at: 2026-08-13
---

# Esc 取消、设置可读性与每日字符统计技术设计

## 1. 范围与非目标

- 范围：在录音生命周期内监听本地与全局 Esc 并取消录音；去除录音浮层重复提示；新增本地每日字符聚合；主页展示当日值；调整设置页语义字体。
- 非目标：不把 Esc 变成退出应用，不永久占用或拦截其他应用的 Esc，不修改云端 ASR / 改写协议，不迁移输入历史，不新增统计趋势接口，不引入数据库或第三方依赖。

## 2. 约定与当前系统

- `VoiceInputCore` 承担可测试的值对象、计数策略和文件存储；`VoiceInput` 可执行目标承担 AppKit 生命周期、SwiftUI 状态和界面。
- 当前真实完成路径为 `RealtimeASRClient → RewriteClient → SpeechResultFactory → ApplicationModel.completeRecording → CrossApplicationTextInputClient / LocalInputHistoryStore`。
- 演示历史通过 `commitCompletedInput` 进入；QA 模拟和波形预览也可能调用 `completeRecording`，因此统计资格不能仅依据“已进入历史”。
- 本地文件沿用 `~/Library/Application Support/VoiceInput`，目录 `0700`、文件 `0600`、JSON 原子写入。
- 诊断日志只允许记录组件、事件、字符数量和错误类别，不记录音频或正文。

## 3. 分层架构

```mermaid
flowchart LR
    A["真实语音完成管线"] --> P["DailyCharacterCountingPolicy"]
    P --> M["ApplicationModel"]
    M --> S["LocalDailyCharacterStatisticsStore"]
    S --> F["daily-character-statistics.json"]
    M --> H["HomeView 今日生成"]
    K["RecordingEscapeMonitor"] --> M
    M --> C["cancelRecording"]
    C --> R["AudioRecorder / RealtimeASRClient"]
    M --> O["RecorderPanel 单一控制提示"]
```

| 层 | 组件 | 职责 | 依赖方向 |
| --- | --- | --- | --- |
| Core 策略 | `DailyCharacterCountingPolicy` | 判断生产完成资格并以 `String.count` 计算非空最终文本 | 仅 Foundation |
| Core 数据 | `DailyCharacterStatisticsFile`、`DailyCharacterStatisticsStoreError` | JSON 版本、日期到数量映射、错误 | 仅 Foundation |
| Core 存储 | `LocalDailyCharacterStatisticsStore` | 读取、按日本地增加、原子写入、权限、QA 临时路径 | 依赖 Core 数据 |
| Core 策略 | `RecordingEscapeCancellationPolicy` | 仅在录音态接受首个非重复 Escape 键 | 仅 Foundation |
| App 输入边界 | `RecordingEscapeMonitor` | 录音期间安装本地 / 全局 `NSEvent.keyDown` 监听并在离开录音态时移除 | 依赖 AppKit 与 Core 策略 |
| App 状态 | `ApplicationModel` | 发布今日数量、刷新日期、在真实完成时记录；根据 `recorderState` 管理 Esc 监听并复用 `cancelRecording()` | 依赖 Core 与现有 App 客户端 |
| UI | `HomeView`、`SettingsView`、`RecorderPanel` | 展示统计、语义字体和去重后的录音状态 / 控制提示 | 依赖 `ApplicationModel` |

## 4. 协议契约

### 4.1 本地聚合操作

| 项目 | 契约 |
| --- | --- |
| 参与方 | `ApplicationModel` 调用 `LocalDailyCharacterStatisticsStore` |
| 传输 | 同进程同步方法调用；磁盘 JSON |
| 方向 | App → Store → 本地文件；Store → App 返回当日总数 |
| 模式 / 版本 | 单请求同步；文件 `version = 1` |
| 操作 | `total(for:calendar:)`；`record(characterCount:at:calendar:)` |
| 元数据 | 完成时间 `Date`、本地 `Calendar`；不传正文 |
| 关联 | 无跨请求 ID；单个 `record` 调用对应一次生产完成事件 |
| 顺序 | 先计算最终文本与资格，再记录聚合，再继续历史 / 输入结果反馈 |
| 状态 | 日期键不存在视为 `0`；记录成功返回更新后的该日总数 |
| 超时 | 不设置网络超时；同步本地小文件操作 |
| 重试 | App 不自动重试，防止重复累计；下次启动或完成重新读取 |
| 幂等 | `record` 本身非幂等；调用点必须保证每次完成只调用一次 |
| 取消 | 写入开始后使用原子文件写；无中途取消协议 |
| 背压 | 不适用，完成事件串行位于 `@MainActor` 模型 |
| 状态码 | 不适用；使用 Swift 返回值和抛错 |
| 错误 | `unsupportedVersion`、`invalidCount`、`overflow` 和 Foundation 文件错误 |
| 兼容 | 文件缺失返回空统计；未知版本拒绝读取且不覆盖原文件 |

### 4.2 日期键

- 使用固定 Gregorian 日历并采用传入日历的时区，把完成时间格式化为 `yyyy-MM-dd`。
- 生产调用传入 `Calendar.autoupdatingCurrent`；测试传入固定时区日历。
- 日期键只表达完成时所在地自然日。用户更改时区后，既有日期键不重写；新的完成事件按新时区归属。

### 4.3 Esc 取消操作

| 项目 | 契约 |
| --- | --- |
| 参与方 | `NSEvent → RecordingEscapeMonitor → ApplicationModel → AudioRecorder / RealtimeASRClient` |
| 传输 | 录音期间同时安装本地与全局 `.keyDown` 事件监听；无网络协议 |
| 方向 | 本地事件可返回 `nil` 消费；全局事件只观察，不能阻止其到达当前前台应用 |
| 操作 | `setRecordingActive(_:)`、`handleEscape()`、`cancelRecording()` |
| 事件判定 | `keyCode == 53`、`isARepeat == false` 且当前状态为 `.recording` |
| 顺序 | `recorderState` 进入 `.recording` 后启用；Esc 回调切回主队列；先停止计时 / 录音 / ASR，再把状态改为 `.cancelled`；状态变化立即移除监听 |
| 幂等 | 同一次按键的重复事件忽略；离开 `.recording` 后后续事件不再触发 |
| 取消与超时 | 不等待 ASR 或改写完成；不产生历史或统计；一秒后从 `.cancelled` 返回 `.idle` |
| 错误 | 全局监听创建失败时保留本地 `onExitCommand` 兼容并记录脱敏错误类别；不得伪装跨应用可用 |
| 兼容 | 现有 Fn / Carbon 热键、快捷键捕获、菜单退出与窗口关闭语义保持不变 |

## 5. 数据契约

### 5.1 文件位置与结构

- 生产文件：`~/Library/Application Support/VoiceInput/daily-character-statistics.json`。
- QA 隔离：仅接受 `--qa-statistics-file <临时目录绝对路径>`，否则回退生产路径。

```json
{
  "version": 1,
  "dailyTotals": {
    "2026-08-12": 1280,
    "2026-08-13": 96
  }
}
```

### 5.2 不变量

- `version` 必须为 `1`。
- 日期键必须符合 `yyyy-MM-dd`；读取时忽略无效日期键不得静默接受，整体返回结构错误。
- 数量必须为非负 `Int`；增加量必须大于 `0`。
- 加法溢出必须抛出 `overflow`，不得回绕为负数。
- 文件不包含正文、原声、改写、音频、模型、应用目标或历史 ID。

### 5.3 生命周期与迁移

- 首次运行不预创建文件；第一次生产完成结果时创建。
- 本次没有旧统计数据，`version = 1` 无迁移。
- 完整本地历史开关、历史删除和历史撤销不修改聚合文件。
- 不设计自动清理或保留期限；每日键的体积远小于正文历史。

## 6. 核心流程

### 6.1 应用启动与前台刷新

1. `ApplicationModel` 创建 Store。
2. 使用当前日期读取当日总数并发布到 `todayGeneratedCharacterCount`；读取失败发布 `0` 并写脱敏错误类别。
3. `applicationDidBecomeActive` 刷新系统状态后再次读取当日值，使跨日返回前台正确更新。

### 6.2 真实完成计数

1. `completeRecording` 从输出模式选出 `finalText`。
2. 调用 `DailyCharacterCountingPolicy`；只有生产完成且去除空白后非空才返回 `String.count`。
3. 在真实 ASR 路径传入 `isEligibleCompletion = true`；QA 模拟、波形预览和演示不进入记录调用。
4. Store 读取现有文件、按完成日期增加、原子写入并返回新总数。
5. App 发布新总数；存储失败时只在内存中增加本次字符并记录 `error_category`。
6. 继续现有历史与跨应用输入反馈；目标写入失败不回滚统计。

### 6.3 跨应用 Esc 取消

1. `recorderState` 进入 `.recording` 后，`ApplicationModel` 调用 `RecordingEscapeMonitor.setRecordingActive(true)`。
2. Monitor 安装本地与全局 `.keyDown` 监听；两条路径共享 `RecordingEscapeCancellationPolicy`，只接受首次 Escape。
3. 回调切到主队列执行 `handleEscape()`；该方法确认仍为 `.recording` 后调用既有 `cancelRecording()`。
4. `cancelRecording()` 停止计时器和录音，取消处理任务与 ASR，清空捕获目标、实时正文和波形，不提交历史或统计。
5. `recorderState` 改为 `.cancelled` 触发 Monitor 停止；浮层显示“已取消 / 没有写入内容”后回到 `.idle` 并隐藏。
6. 完成、失败、退出应用与 `deinit` 同样停止 Monitor，避免生命周期外残留监听。

## 7. 变更点

| 动作 | 位置 | 责任 |
| --- | --- | --- |
| 新建 | `mac-app/Sources/VoiceInputCore/DailyCharacterStatistics.swift` | 计数策略、日期键、JSON Store、权限与 QA 路径 |
| 修改 | `mac-app/Sources/VoiceInput/HomeView.swift` | 新增“今日生成”指标和可访问性 |
| 修改 | `mac-app/Sources/VoiceInput/SettingsView.swift` | 集中语义字体并替换过小字号 |
| 新建 | `mac-app/Sources/VoiceInputCore/RecordingEscapeCancellation.swift` | Escape 键值、录音资格和重复事件策略 |
| 新建 | `mac-app/Sources/VoiceInput/RecordingEscapeMonitor.swift` | 本地 / 全局 Esc 监听的录音生命周期管理 |
| 修改 | `mac-app/Sources/VoiceInput/ApplicationModel.swift` | Store 注入、今日状态、真实完成计数、跨日刷新、安全退出及 Esc 监听启停 |
| 修改 | `mac-app/Sources/VoiceInput/RecorderPanel.swift` | 标题、无正文提示、底栏与计时去重，可访问性提示分离 |
| 修改 | `mac-app/Tests/VoiceInputCoreTests/main.swift` | 计数、日期、持久化与 Escape 资格测试 |
| 修改 | `mac-app/Resources/Info.plist`、`mac-app/scripts/verify-release-app.sh` | 版本与构建号同步递增 |
| 生成 | `mac-app/dist/VoiceInput.app` 与版本化 ZIP | 同一稳定签名 Release 工件 |

无删除文件，无生成 API 客户端或数据库迁移。

## 8. 备选方案与取舍

- 不从 `input-history.json` 汇总：历史可关闭、会过期且最多保留有限条，无法满足独立统计。
- 不把正文或每次输入明细写入统计文件：每日总量足够完成当前目标并减小隐私暴露。
- 不在 `commitCompletedInput` 内计数：演示与 QA 也会调用该方法，容易污染生产统计。
- 不使用仅窗口内 `onExitCommand`：非激活浮层和跨应用录音时没有可靠焦点。
- 不使用永久 Carbon Esc 热键或 `CGEventTap`：会扩大对其他应用键盘行为的影响；当前目标只要求取消生效，不要求吞掉前台应用收到的 Esc。
- 不移除既有 `onExitCommand`：它继续作为 VoiceInput 自身获得键盘事件时的本地兼容路径。

## 9. 验证计划

- 单元：字符定义、空白、组合字符、生产资格、日期键、跨日、累计、重启、权限、未知版本、负数和溢出。
- 本地集成：真实临时目录 JSON 原子读写、QA 路径限制、损坏文件不覆盖。
- 云端回归：使用现有本地模型配置和 `.env.integration.local` 执行真实改写服务测试；真实 ASR / 完成统计通过正式 App 语音 UI 用例验证。
- UI：先在 0.1.14 正式包复现其他应用前台时 Esc 无效和重复提示；再用新正式包验证同一路径取消成功、统计不变、浮层文案 / 计时不重复；回归设置字号、主页统计和版本一致性。
- 发布：核心回归、Release 构建、稳定签名验证、ZIP 完整性、dist 与 `/Applications` 哈希一致性。

## 10. 开放决定与批准

- 开放决定：无。
- 文档状态：已批准。
- 评审人：用户。
- 批准日期：2026-08-13。
- 批准依据：用户批准实施，并在 2026-08-13 明确澄清 Esc 取消场景与浮层重复文案；本设计按该澄清修订。
