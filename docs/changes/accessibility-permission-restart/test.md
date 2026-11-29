---
change_id: accessibility-permission-restart
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
  - REQ-005
status: 已批准
updated_at: 2026-08-15
---

# 辅助功能授权完成后的重启提示测试设计

## 1. 范围、输入与环境

### 1.1 测试范围

- 辅助功能权限从未授权变为已授权时的单次重启提示。
- “立即重启”“稍后”和重启失败的状态转换与恢复入口。
- 当前运行 Bundle 的真实重新启动、旧实例退出和新实例启动。
- 系统页与单独 `Fn` 快捷键区域的状态、文案、键盘和无障碍行为。
- 已授权启动、仍未授权、权限撤销以及普通组合快捷键的回归行为。
- 新 Release 版本、ZIP、安装包、签名与主二进制一致性。

### 1.2 测试输入

- 正式安装包：`/Applications/VoiceInput.app`。
- 正式 Bundle ID：`com.panghu.voiceinput`。
- 快捷键配置：单独 `Fn`；普通组合回归使用 `Control + Option + Space`。
- 权限序列：未授权 → 已授权；已授权启动；已授权 → 未授权 → 已授权。
- 弹窗操作：`立即重启`、`稍后`、`Escape`、`Return`。
- 受控失败：测试替身返回无法重新打开应用，不执行真实退出。

### 1.3 环境假设

- macOS 图形会话已解锁，Computer Use 可以读取和操作声流及系统设置。
- Release App 使用仓库现有稳定本地签名 `VoiceInput Local Code Signing`，不是 ad-hoc QA 副本。
- 用户允许测试期间临时移除再恢复 `/Applications/VoiceInput.app` 的辅助功能授权。
- 权限测试完成后保留正式安装包为已授权状态；不修改麦克风、登录项或云端配置。
- 物理 `Fn` 最终验收由用户手工按键，自动化不得冒充物理键盘结果。

### 1.4 不在范围

- 不调用 DashScope ASR 或改写模型；本次变更不触及云端协议。
- 不录制或保存音频、转写正文、API Key 或其他敏感数据。
- 不重新验证跨应用文本写入正文，只确认重启后的 `Fn` 监听可由物理按键触发录音浮层。
- 不修改麦克风、登录项、输入监控或屏幕录制权限。

## 2. 需求与风险映射

| 需求 | 主要风险 | 覆盖用例 |
| --- | --- | --- |
| REQ-001 | 已授权启动误弹、仍未授权误弹、同一次授权重复弹框 | UT-060、UT-061、UI-060、UI-061 |
| REQ-002 | 先退出后启动导致应用消失、启动错误副本、重复提交、失败静默 | UT-062、UT-063、UI-062 |
| REQ-003 | “稍后”后入口丢失、重复弹框、状态跨重启错误保留 | UT-061、UI-061、UI-062 |
| REQ-004 | 点击按钮伪造成功、普通组合快捷键受阻、重启后未重新读取权限 | UT-060、UT-064、UI-060、UI-063 |
| REQ-005 | 版本、ZIP、安装包、签名或二进制不一致 | UT-065、UI-064 |

## 3. 外部依赖矩阵

| 外部依赖 | 用途 | 环境 / 端点 | 账号或数据 | 权限 | 所需变量 / 配置 | 敏感性 | 确认状态 | 副作用与清理 | 用例 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| macOS Accessibility TCC | 产生真实未授权到已授权转换 | 当前已登录 macOS；系统设置“隐私与安全性 → 辅助功能” | `/Applications/VoiceInput.app` | 用户可移除并重新允许正式包 | 无 | 权限状态敏感，不记录其他应用列表 | 已确认 | 测试中暂时撤销；结束时恢复声流已授权 | UI-060、UI-062、UI-063 |
| macOS `Process` 与 Launch Services | 在保持 `LSMultipleInstancesProhibited=true` 时，等待旧 PID 退出后重新打开当前 Bundle | 当前图形会话；`/bin/sh`、`/usr/bin/open` | 当前 Release App 完整路径与旧 PID | 当前用户可启动应用 | 无 | 完整用户路径不得写入 UI 错误文案 | 已由需求确认 | 旧进程退出、新进程保留；测试后只保留一个正式实例 | UI-062 |
| 本地代码签名与 login keychain | 构建稳定身份并保持 TCC 目标一致 | 仓库签名脚本与本机钥匙串 | `VoiceInput Local Code Signing` | 钥匙串可用于 codesign | 现有签名配置 | 签名身份非秘密；不得输出钥匙串内容 | 执行前检查 | 不创建或导入新证书；保持现有身份 | UI-060、UI-064 |
| 物理 Mac 键盘 | 验证重启后全局 `Fn` 真正可触发 | 当前 Mac，正式 App 在后台 | 一次开始、一次结束或取消 | 用户可手工按物理 `Fn` | 无 | 不记录输入正文 | 已确认，执行时需用户手工操作 | 触发后立即取消，不保留录音或历史 | UI-063 |
| Computer Use | 操作真实 UI 并保存截图 | 已解锁图形会话 | 无敏感测试正文 | Accessibility 与 Screen Recording | 无 | 截图不得包含其他应用或秘密 | 执行前检查 | 证据保存到本变更目录，只保留无敏感画面 | UI-060 至 UI-064 |
| 本地文件系统与 `/Applications` | Release 安装、ZIP 与哈希校验 | `mac-app/dist`、`/Applications/VoiceInput.app` | 新版本 App 和 ZIP | 当前用户可构建和安装 | 无 | 不含秘密 | 已由仓库规则确认 | 安装新版本；保留 ZIP；不删除旧历史 ZIP | UI-064 |

### 3.1 待用户确认清单

- 是否允许测试时临时关闭并重新开启 `/Applications/VoiceInput.app` 的辅助功能权限，结束后保持“已授权”。
- 是否可以在安装新版本并重启后，由用户手工按一次物理 `Fn` 开始，再按一次结束或按 `Esc` 取消，用于最终硬件验收。

如果任一项未确认，相应用例必须记为“阻塞”，不得以 Mock、组合键或静态代码检查替代。

## 4. 单元测试

### UT-060 权限转换只触发真实授权完成

- 目标：证明只有本次运行中的未授权到已授权转换触发重启提示。
- 需求：REQ-001、REQ-004。
- 边界：权限重启策略的纯状态转换。
- 前置与数据：初始未授权、初始已授权、重复刷新、撤销后重新授权。
- 步骤：依次输入 `false → false`、启动 `true`、`false → true → true`、`true → false → true`。
- 预期：前两组不提示；第一处 `false → true` 提示一次；重复 `true` 不提示；撤销后再次授权可提示一次。
- 自动化目标：`mac-app/Tests/VoiceInputCoreTests/main.swift`。

### UT-061 稍后状态与提示抑制

- 目标：证明选择稍后后保留等待重启状态，但窗口激活和手动刷新不重复弹框。
- 需求：REQ-001、REQ-003。
- 边界：重启提示状态机。
- 前置与数据：状态由未授权转已授权，随后输入稍后、刷新、页面切换等事件。
- 步骤：触发提示；选择稍后；重复输入已授权刷新；模拟正常新进程初始化。
- 预期：等待状态保持；不再次请求弹框；新进程初始已授权时状态为正常而不是等待重启。
- 自动化目标：`mac-app/Tests/VoiceInputCoreTests/main.swift`。

### UT-062 重启成功顺序与防重复

- 目标：证明先成功发起当前 Bundle，再允许旧实例退出，且重复点击只发起一次。
- 需求：REQ-002。
- 边界：应用重启协调逻辑与受控启动器。
- 前置与数据：受控启动器返回成功；当前 Bundle URL 为测试固定值。
- 步骤：连续两次请求立即重启；记录启动请求、状态和退出请求顺序。
- 预期：只收到一次当前 Bundle 启动请求；启动成功后才产生退出请求；状态进入正在重启。
- 自动化目标：`mac-app/Tests/VoiceInputCoreTests/main.swift` 或最小应用层测试入口。

### UT-063 重启失败保留当前实例

- 目标：证明无法发起新实例时不退出，并保留脱敏错误和重试入口。
- 需求：REQ-002、REQ-003。
- 边界：受控启动失败。
- 前置与数据：启动器返回测试错误，其中包含临时路径。
- 步骤：请求立即重启；检查退出调用、用户文案和再次请求能力。
- 预期：没有退出请求；状态为重启失败；用户文案不含完整路径或堆栈；第二次请求可执行。
- 自动化目标：`mac-app/Tests/VoiceInputCoreTests/main.swift` 或最小应用层测试入口。

### UT-064 普通组合快捷键不受待重启状态阻塞

- 目标：证明等待重启只改变辅助功能反馈，不改变普通组合快捷键注册策略。
- 需求：REQ-004。
- 边界：快捷键与重启状态组合策略。
- 前置与数据：单独 `Fn`、`Control + Option + Space`；正常与等待重启状态。
- 步骤：对两类配置计算是否显示 Fn 重启提醒和是否允许原注册路径。
- 预期：单独 `Fn` 显示提醒；普通组合不显示提醒，继续使用原 Carbon 注册路径。
- 自动化目标：`mac-app/Tests/VoiceInputCoreTests/main.swift`。

### UT-065 版本展示保持 Bundle 单一来源

- 目标：防止新增提示影响系统页只读版本契约。
- 需求：REQ-005。
- 边界：现有 `ApplicationVersion`。
- 前置与数据：本次新版本号与构建号。
- 步骤：由测试构造对应 Info 字典并读取展示结果。
- 预期：格式仍为 `<CFBundleShortVersionString> (<CFBundleVersion>)`。
- 自动化目标：复用 `mac-app/Tests/VoiceInputCoreTests/main.swift` 现有版本用例。

## 5. UI 与真实外部依赖测试

### UI-060 真实授权转换显示单次重启确认框

- 目标：验证正式安装包经过真实 TCC 授权后出现一次正确确认框。
- 需求：REQ-001、REQ-004。
- 边界：正式 Release App、macOS Accessibility TCC、SwiftUI 界面。
- 前置与数据：安装新 Release；退出所有同 Bundle ID 的 QA 副本；正式包未授权；快捷键为单独 `Fn`；图形会话已解锁。
- 步骤：
  1. 通过完整路径启动 `/Applications/VoiceInput.app`。
  2. 在“系统”页确认状态为 `需要辅助功能权限`。
  3. 点击“授权辅助功能”，在系统设置中允许该正式包。
  4. 返回声流，观察确认框。
  5. 再次激活窗口和刷新状态，确认没有第二个确认框。
- 检查点：标题、正文、“立即重启”“稍后”完整；背景页面显示 `已授权，等待重启`；无其他同 ID 实例。
- 截图证据：
  - `evidence/UI-060-accessibility-not-authorized.jpeg`
  - `evidence/UI-060-restart-alert.jpeg`
- 报告渲染：在 `test-report.md` 的 UI-060 结果旁使用 `![UI-060 - 未授权入口](evidence/UI-060-accessibility-not-authorized.jpeg)` 与 `![UI-060 - 授权完成后的重启确认框](evidence/UI-060-restart-alert.jpeg)`。
- 清理：暂不退出，为 UI-061 或 UI-062 保留现场。

### UI-061 稍后、键盘与持续恢复入口

- 目标：验证选择稍后、`Escape` 语义、行内入口、窄窗口和无障碍标签。
- 需求：REQ-001、REQ-003。
- 边界：真实 SwiftUI UI。
- 前置与数据：UI-060 的确认框正在显示；快捷键为单独 `Fn`。
- 步骤：
  1. 使用 `Escape` 选择“稍后”。
  2. 切换到其他页面再返回“系统”，确认不重复弹框。
  3. 查看辅助功能行的 `已授权，等待重启` 与“立即重启”。
  4. 打开“录音与输入”，确认单独 `Fn` 提醒与“立即重启”。
  5. 缩窄窗口到项目支持的最小宽度，检查换行和按钮完整性。
  6. 读取可访问性树，核对状态与操作标签。
- 检查点：提示只关闭一次；两个页面均有恢复入口；无裁切、横向溢出或只靠颜色表达；焦点顺序正确。
- 截图证据：
  - `evidence/UI-061-system-restart-pending.jpeg`
  - `evidence/UI-061-system-restart-pending-narrow.jpeg`
  - `evidence/UI-061-shortcut-restart-pending.jpeg`
- 报告渲染：在 UI-061 结果旁以内联 Markdown 图片渲染两张截图。
- 清理：保留等待重启状态，进入 UI-062。

### UI-062 一键重启正式安装包

- 目标：验证一键重启启动同一路径的新实例，旧实例退出且等待状态不跨进程保留。
- 需求：REQ-002、REQ-003、REQ-004。
- 边界：独立系统助手进程、Launch Services、正式 Bundle、进程生命周期与单实例约束。
- 前置与数据：UI-061 的正式 App 等待重启；记录旧 PID、完整 Bundle 路径和版本。
- 步骤：
  1. 从系统页点击“立即重启”。
  2. 等待新实例打开，记录新 PID、完整 Bundle 路径和版本。
  3. 确认旧 PID 退出、只剩一个正式实例。
  4. 打开“系统”，确认辅助功能显示 `可监听 Fn 并写入其他应用`，不显示等待重启或重复确认框。
- 检查点：新 PID 与旧 PID 不同；路径严格等于 `/Applications/VoiceInput.app`；版本为本次 Release；旧实例不存在；只剩一个进程。
- 截图证据：`evidence/UI-062-relaunched-authorized.jpeg`。
- 报告渲染：`![UI-062 - 同一正式安装包重启后已授权](evidence/UI-062-relaunched-authorized.jpeg)`。
- 清理：保留新正式实例和已授权状态。

### UI-063 重启后的物理 Fn 门禁

- 目标：验证重启后正式进程实际建立全局 `Fn` 监听。
- 需求：REQ-004。
- 边界：macOS Accessibility、物理键盘、正式 App 全局事件监听。
- 前置与数据：UI-062 通过；声流在后台；麦克风权限状态不作为本用例变更目标。
- 步骤：
  1. 用户在另一个普通应用前台手工按一次物理 `Fn`。
  2. 观察声流录音浮层或明确的麦克风门禁反馈。
  3. 若已进入录音，再按一次 `Fn` 结束或按 `Esc` 取消。
- 检查点：正式 App 在后台收到物理 Fn；结果不能由组合键或应用内事件替代。
- 截图证据：若出现无敏感内容的录音浮层，保存 `evidence/UI-063-physical-fn-after-restart.png` 并在报告中渲染；若工具无法在物理操作时截图，记录准确观察和人工确认人。
- 清理：取消录音，不保留音频、转写、历史或统计结果。

### UI-064 Release 版本与安装一致性

- 目标：验证本次新版本的正式产物、安装包和界面一致。
- 需求：REQ-005。
- 边界：Release 构建、签名、ZIP、本地安装和系统页。
- 前置与数据：源代码与版本已更新；本机稳定签名可用。
- 步骤：
  1. 运行完整核心测试与 Release 构建。
  2. 运行 `mac-app/scripts/verify-release-app.sh`。
  3. 检查 ZIP 可列出并解包到隔离临时目录。
  4. 安装同一构建到 `/Applications/VoiceInput.app`。
  5. 比对 `dist`、ZIP 解包和 `/Applications` 三份主二进制 SHA-256。
  6. 用正式安装包打开“系统”，核对界面版本与构建号。
- 检查点：`Info.plist`、验证脚本、ZIP 文件名和界面完全一致；稳定签名有效；三份哈希相同。
- 截图证据：`evidence/UI-064-installed-version.jpeg`。
- 报告渲染：`![UI-064 - 正式安装包版本](evidence/UI-064-installed-version.jpeg)`。
- 清理：保留本次正式安装包和 ZIP；退出临时解包副本，不修改生产配置。

## 6. 基线、执行顺序与命令

1. 变更前运行：
   - `swift run --package-path mac-app -c release VoiceInputCoreTests`
2. 单元实现阶段运行同一命令，记录新增用例先失败、实现后通过的结果与耗时。
3. 构建：
   - `./mac-app/scripts/build-app.sh`
4. 发布验证：
   - `./mac-app/scripts/verify-release-app.sh`
5. ZIP 完整性：使用系统 ZIP 列表与隔离解包检查，不覆盖 `dist/VoiceInput.app`。
6. 安装后通过完整路径启动 `/Applications/VoiceInput.app`，再执行 UI-060 至 UI-064。

每条命令、退出状态、单用例和总耗时必须写入 `test-report.md`。如果签名钥匙串、图形会话、TCC 操作、Computer Use 或用户物理按键不可用，对应用例标记为“阻塞”。

## 7. 夹具、受控依赖与清理

- 权限与提示策略的单元测试使用纯布尔状态序列，不调用真实 TCC。
- 重启成功 / 失败顺序单元测试使用受控启动器，只证明状态与调用顺序，不作为真实 `NSWorkspace` 通过证据。
- 真实系统助手与 Launch Services 只由 UI-062 的正式安装包验证；单元测试不替代旧 PID 退出后重新打开同一路径的进程证据。
- 截图保存在 `docs/changes/accessibility-permission-restart/evidence/`，不得包含 API Key、转写正文、系统中其他应用的权限列表或个人路径细节。
- 测试结束只保留一个 `/Applications/VoiceInput.app` 正式实例，并把它恢复为辅助功能已授权；临时 QA 实例全部退出。
- 不删除用户历史、配置、日志或旧 ZIP；测试不得调用云端模型。

## 8. 有意不覆盖

- 不自动化点击物理 `Fn`；该能力保留为 UI-063 人工硬件门禁。
- 不通过破坏真实 Bundle 路径制造重启失败；失败路径由受控单元测试覆盖，真实成功边界由 UI-062 覆盖。
- 不执行真实语音转写或跨应用正文写入，因为本次变更不修改这些链路，且会引入不必要的敏感正文与云端调用。

## 9. 批准

- 状态：已批准
- 外部依赖：macOS Accessibility TCC、系统助手与 Launch Services、稳定代码签名、物理键盘、Computer Use、本地安装路径
- 批准人：用户
- 批准依据：用户于 2026-08-15 回复“继续”，确认按清单继续真实 TCC 与物理 `Fn` 验收
- 更新日期：2026-08-15
