---
change_id: voice-input-mvp
status: 实现中
updated_at: 2026-08-14
---

# 声流原型任务

## 2026-08-14 修复改写完成后 Web/Electron 输入框未写入

- [x] `SHARED-016` 核对已批准的跨应用写入契约与真实失败证据
  - 需求：REQ-034、REQ-039
  - 依赖：用户 2026-08-13 明确修复指令，已批准 `prd.md`、`tech.md`、`test.md`
  - 设计：`tech.md` 24、`test.md` 19
  - 文件：修改 `tech.md`、`test.md`、`task.md`
  - 结果：真实改写已成功，日志却连续记录 `insertion_outcome=inserted`；定位为 `kAXSelectedTextAttribute` 成功返回不能证明 Web/Electron 输入框已实际接收文本
- [x] `TEST-025` 建立定向粘贴优先策略的预期失败回归
  - 需求：REQ-034、REQ-039
  - 依赖：SHARED-016
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`；创建 `prototype/qa/input-insertion-regression.html`
  - 测试：UT-053、UI-060
  - 验证：实现前 UT-053 因 `CrossApplicationTextInsertionPlan` 不存在而编译失败，耗时 `3.59s`、退出 `1`；UI-060 修复前 Web 输入框仍为空、`input` 事件为 `0`，诊断日志却记录 `insertion_outcome=typed`
- [x] `BE-019` 改为剪贴板定向粘贴优先，Unicode 与 AX 降级
  - 需求：REQ-034、REQ-039
  - 依赖：TEST-025
  - 设计：`tech.md` 24.2
  - 文件：创建 `mac-app/Sources/VoiceInputCore/CrossApplicationTextInsertionPlan.swift`、`CrossApplicationTextTargetGate.swift`；修改 `mac-app/Sources/VoiceInput/CrossApplicationTextInputClient.swift`
  - 测试：UT-053、UI-060
  - 验证：初版全局 HID 因未确认激活完成而把三次 QA 文本误投 Codex；最终实现改用 `NSWorkspace` 请求目标激活并以实际前台 PID 作发送硬门禁，激活未确认时只返回 `.copiedToClipboard`；核心回归 `189 通过，0 失败`
- [x] `TEST-026` 执行核心、真实系统边界与改写回归
  - 需求：REQ-034、REQ-039
  - 依赖：BE-019
  - 文件：修改 `test-report.md`；创建 `mac-app/qa/native-web-input-insertion-0.1.17-20260814.png`
  - 测试：UT-053、API-008、UI-060
  - 验证：核心 `189 通过，0 失败`；真实 `qwen-flash` 三类排版均 HTTP `200`；真实安装包将固定非敏感文本精确写入 Chrome 本地 Web 输入框一次，`input` 事件为 `1`，日志为 `pasted`
- [x] `INT-017` 升版、构建、稳定签名、压缩、安装与一致性校验
  - 需求：REQ-034、REQ-039
  - 依赖：BE-019、TEST-026
  - 文件：修改 `mac-app/Resources/Info.plist`、`mac-app/scripts/verify-release-app.sh`；生成版本化 ZIP
  - 测试：UI-061
  - 验证：设置页、Info.plist、验证脚本、ZIP 文件名和 `/Applications` 均为 `0.1.17 (18)`；dist 与安装主程序 SHA-256 均为 `9e1a76c0142769f2ad01d69cf97688655c31c71bdfd0f99294da6fe241adbf79`

## 2026-08-11 默认改写模型切换为千问 Flash

- [x] `SHARED-015` 固化 Flash 默认、Plus 回退和非思考契约
  - 需求：REQ-043
  - 依赖：用户明确切换要求
  - 设计：`prd.md` 23、`tech.md` 23、`test.md` 18
  - 文件：修改三份设计文档与本任务台账
  - 测试：UT-039、API-003、UI-053
  - 结果：默认与当前配置切到 `qwen-flash`；保留 `qwen-plus` 可选回退，ASR、端点、密钥和 `enable_thinking=false` 契约不变
- [x] `TEST-023` 添加并运行 Flash 切换预期失败测试
  - 需求：REQ-043
  - 依赖：SHARED-015
  - 文件：修改 `VoiceInputCoreTests/main.swift`、`VoiceInputRewriteIntegrationTests/main.swift`
  - 验证：UT-039 因两个默认值仍为 Plus 失败；API-003 因当前配置仍为 Plus 在联网前失败
  - 结果：核心测试 `131 通过，2 失败`，仅两个 Flash 默认断言失败；API-003 输出 `expected=qwen-flash actual=qwen-plus` 并在联网前退出 `1`
- [x] `BE-018` 切换新安装默认与当前用户改写模型
  - 需求：REQ-043
  - 依赖：TEST-023
  - 文件：修改 `ModelConfiguration.swift`、`LocalModelConfiguration.swift` 与本机 `model-config.json`
  - 验证：只改变 `rewrite.model`；Plus 枚举、ASR、端点、API Key 与权限不变
  - 结果：两个默认入口与当前配置均为 `qwen-flash`；脱敏对比确认其他配置字段未变，文件权限仍为 `0600`
- [x] `TEST-024` 执行 Flash 核心回归与真实 API-003
  - 需求：REQ-043
  - 依赖：BE-018
  - 文件：更新 `test-report.md`
  - 验证：全部核心测试；真实 qwen-flash HTTP/结构/reasoning/保护词与脱敏耗时证据
  - 结果：最终核心回归 `133/133`；两次真实 Flash 云端调用分别为 `558ms`、`976ms`，均 HTTP `200`、空 reasoning、四字段可解析、保护词 `5/5`
- [x] `INT-016` 升级 `0.1.9 (10)` 并完成签名、ZIP、安装和 UI-053
  - 需求：REQ-037、REQ-043
  - 依赖：TEST-024
  - 文件：修改 `Info.plist`、`verify-release-app.sh`、`test-report.md`；生成 ZIP 与 UI 截图
  - 验证：源码/`dist`/安装/设置页/ZIP 版本一致；设置页显示千问 Flash；主二进制 SHA-256 相同
  - 结果：稳定签名、版本化 ZIP、覆盖安装与发布门禁通过；正式设置页显示千问 Flash 和 `0.1.9 (10)`，`dist`/安装主二进制 SHA-256 相同

## 2026-08-11 千问改写显式关闭思考模式

- [x] `SHARED-014` 固化保留千问体系并显式关闭思考的协议契约
  - 需求：REQ-042
  - 依赖：用户明确要求
  - 设计：`prd.md` 22、`tech.md` 22、`test.md` 17
  - 文件：修改四份设计文档与本任务台账
  - 测试：UT-038、API-002、UI-052
  - 结果：ASR、模型列表、DashScope 端点与回退保持不变；两类改写请求统一要求顶层 `enable_thinking=false`
- [x] `TEST-021` 添加并运行关闭思考的预期失败测试
  - 需求：REQ-042
  - 依赖：SHARED-014
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 验证：实现前 UT-038 必须因正式改写与连接验证请求缺少 `enable_thinking=false` 失败
  - 结果：`129 通过，2 失败`；两项失败精确对应两个请求缺少目标字段
- [x] `BE-017` 为千问正式改写与连接验证显式关闭思考
  - 需求：REQ-042
  - 依赖：TEST-021
  - 文件：修改 `SpeechPipeline.swift`、`ModelValidationRequestBuilder.swift`
  - 验证：UT-038；既有 JSON、温度、最小验证和原声回退契约不变
  - 结果：两个请求体顶层均增加布尔值 `enable_thinking=false`；UT-038 与完整核心回归 `131/131` 通过
- [x] `TEST-022` 实现并执行真实千问非思考探针与完整回归
  - 需求：REQ-042
  - 依赖：BE-017
  - 文件：修改 `Package.swift`；创建 `Tests/VoiceInputRewriteIntegrationTests/main.swift`、`.env.integration.example`、`.gitignore`；更新 `test-report.md`
  - 验证：API-002、全部核心测试、Release 构建；不得输出密钥或正文
  - 结果：最终核心回归 `131/131`；两次真实 `qwen-plus` 调用均为 HTTP `200`，最终请求 `2149ms`，空 reasoning、四字段、生产解析和保护词 `5/5` 全部通过
- [x] `INT-015` 升级 `0.1.8 (9)` 并完成稳定签名、ZIP、安装和真实版本门禁
  - 需求：REQ-037、REQ-042
  - 依赖：TEST-022
  - 文件：修改 `Info.plist`、`verify-release-app.sh`、`test-report.md`；生成版本化 ZIP 与 UI-052 截图
  - 验证：发布脚本、ZIP 完整性、`dist`/安装二进制 SHA-256、真实设置页版本一致
  - 结果：稳定签名 App、`VoiceInput-0.1.8-arm64-20260811.zip`、覆盖安装与二进制 SHA 一致性均通过；真实设置页显示千问 Plus 与 `0.1.8 (9)`

## 2026-08-11 本地稳定代码签名接入

- [x] `SHARED-013` 固化默认稳定身份、显式 ad-hoc、时间戳与失败保护契约
  - 需求：REQ-037、REQ-041
  - 依赖：用户已创建并验证 `VoiceInput Local Code Signing`
  - 设计：`prd.md` 21、`tech.md` 21、`test.md` 16
  - 结果：旧包 ad-hoc/CDHash 基线与新包稳定指定要求门禁已定义
- [x] `TEST-019` 添加并运行签名策略预期失败测试
  - 需求：REQ-041
  - 依赖：SHARED-013
  - 文件：创建 `mac-app/scripts/test-signing-policy.sh`
  - 验证：策略实现前必须因缺少解析脚本失败
  - 结果：`1.55s`、退出 `127`，因 `signing-policy.sh` 不存在按预期失败
- [x] `BE-016` 实现稳定身份解析、时间戳策略与失败保护
  - 需求：REQ-041
  - 依赖：TEST-019
  - 文件：创建 `mac-app/scripts/signing-policy.sh`；修改 `build-app.sh`、`verify-release-app.sh`
  - 验证：UT-037、UI-049
  - 结果：默认解析真实本地身份；错误身份退出且不覆盖产物；正式验证拒绝 ad-hoc 与 CDHash 指定要求
- [x] `TEST-020` 升级 `0.1.7 (8)` 并完成核心、Release、签名、ZIP 与安装一致性门禁
  - 需求：REQ-037、REQ-041
  - 依赖：BE-016
  - 文件：修改 `Info.plist`、`verify-release-app.sh`、`test-report.md`
  - 验证：UT-037、UI-049、UI-050
  - 结果：`127/127` 核心测试、Release、稳定签名、ZIP、安装哈希和设置页版本全部通过
- [x] `INT-013` 用真实安装包验收稳定签名、版本和当前辅助功能状态
  - 需求：REQ-041
  - 依赖：TEST-020
  - 证据：真实 codesign 输出、设置页 AX/截图与报告内联图片
  - 验证：不修改 TCC；首次稳定身份授权若待用户操作则准确记为阻塞
  - 结果：签名与 `0.1.7 (8)` UI 通过；辅助功能真实显示待授权，没有修改 TCC
- [ ] `INT-014` 完成一次迁移授权并用下一稳定签名版本验证 TCC 继承
  - 需求：REQ-034、REQ-035、REQ-039、REQ-041
  - 依赖：用户在系统设置中允许当前 `0.1.7 (8)`；INT-013
  - 验证：UI-051；下一版本 CDHash 改变但指定要求不变，安装后无需再次授权且能写入当前 TextEdit
  - 当前：等待用户完成一次辅助功能授权

## 2026-08-11 自动化模拟、当前输入框写入与 Fn 二次按下

- [x] `SHARED-012` 固化模拟输入、完成时当前目标和 Fn Toggle 契约
  - 需求：REQ-034、REQ-035、REQ-038、REQ-039、REQ-040
  - 依赖：用户本轮三项明确要求
  - 设计：`prd.md` 17/20、`interaction.md` 20、`tech.md` 20、`test.md` 15
  - 文件：修改四份设计文档与本任务台账
  - 测试：UT-034、UT-035、UT-036、UI-045 至 UI-048
- [x] `TEST-016` 添加新契约的预期失败测试
  - 需求：REQ-038、REQ-039、REQ-040
  - 依赖：SHARED-012
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 验证：实现前因模拟配置、完成目标策略或 Fn 有效模式缺失而失败
  - 结果：`1.32s`、退出 `1`，三项新接口均按预期缺失
- [x] `BE-015` 实现确定性模拟配置与完成时目标策略
  - 需求：REQ-038、REQ-039
  - 依赖：TEST-016
  - 文件：创建 `QASimulatedInputConfiguration.swift`、`CompletionTextInputTargetPolicy.swift`；修改 `CrossApplicationTextInputClient.swift`、`ApplicationModel.swift`
  - 测试：UT-034、UT-035、UI-045、UI-046
  - 结果：仅隔离 QA 参数可启用固定文本模拟，不访问麦克风或云端；完成时优先重新捕获当前焦点目标，失败再回退录音开始目标和剪贴板
- [x] `FE-026` 实现 Fn 二次按下并统一设置页与浮层文案
  - 需求：REQ-035、REQ-040
  - 依赖：TEST-016
  - 文件：修改 `ShortcutStateMachine.swift`、`ApplicationModel.swift`、`SettingsView.swift`、`RecorderPanel.swift`
  - 测试：UT-036、UI-047
  - 结果：Fn 强制使用 Toggle 状态机；第一次按下开始、释放不结束、第二次按下结束，设置页和浮层文案一致
- [x] `TEST-017` 完成核心与 Release 回归
  - 需求：REQ-038、REQ-039、REQ-040
  - 依赖：BE-015、FE-026
  - 文件：修改 `test-report.md`
  - 验证：全部核心测试和 Release 构建为本轮新鲜结果
  - 结果：最终新鲜回归 `127 通过，0 失败`；Release 构建、三个发布脚本语法检查均通过
- [x] `TEST-018` 升级 `0.1.6 (7)` 并完成 App、ZIP、安装一致性门禁
  - 需求：REQ-037、REQ-040
  - 依赖：TEST-017
  - 文件：修改 `Info.plist`、`verify-release-app.sh`；生成版本化 ZIP
  - 测试：UI-048
  - 结果：`dist` 与 `/Applications` 主二进制 SHA-256 一致；版本化 ZIP 可完整解压，设置页显示 `0.1.6 (7)`
- [x] `INT-012` 用正式安装包执行模拟、当前 TextEdit、Fn 设置与版本验收
  - 需求：REQ-038、REQ-039、REQ-040
  - 依赖：TEST-018
  - 证据：UI-045 至 UI-048 截图与 `test-report.md`
  - 验证：真实边界通过或按 TCC/物理键能力准确记为阻塞，不用 Mock 替代
  - 结果：模拟浮层、隔离数据、剪贴板降级、Fn 设置和版本通过；当前包未获辅助功能权限，TextEdit 自动写入与物理 Fn 子用例准确记为阻塞

## 2026-08-10 版本展示与每次完成后强制打包

- [x] `SHARED-011` 固化版本展示、版本递增、打包、安装和一致性规则
  - 需求：REQ-037
  - 依赖：用户本轮明确要求
  - 设计：`prd.md` 19、`interaction.md` 19、`tech.md` 19、`test.md` 14
  - 文件：修改四份设计文档、`task.md` 与项目 `AGENTS.md`
  - 测试：UT-033、UI-044
- [x] `TEST-014` 添加 UT-033 并确认版本解析能力的预期失败
  - 需求：REQ-037
  - 依赖：SHARED-011
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 验证：实现前因 `ApplicationVersion` 不存在而编译失败
  - 结果：`1.16s`、退出 `1`，编译器报告 `cannot find 'ApplicationVersion' in scope`，符合测试先行预期
- [x] `FE-025` 在设置页系统分组展示当前 Bundle 版本
  - 需求：REQ-037
  - 依赖：TEST-014
  - 文件：创建 `mac-app/Sources/VoiceInputCore/ApplicationVersion.swift`；修改 `SettingsView.swift`
  - 测试：UT-033、UI-044
  - 验证：正式包显示 `0.1.5 (6)`，字段缺失时明确显示“开发构建”
  - 结果：设置页读取当前运行 Bundle；UT-033 四个新增断言全部通过
- [x] `TEST-015` 升级版本并完成核心、Release、发布包、ZIP 与安装一致性门禁
  - 需求：REQ-037
  - 依赖：FE-025
  - 文件：修改 `Info.plist`、`verify-release-app.sh`、`test-report.md`
  - 验证：核心测试、构建、签名、ZIP、版本字段和二进制哈希全部为本轮新鲜结果
  - 结果：`115 通过，0 失败`；Release、签名、ZIP 完整性及安装哈希门禁通过
- [x] `INT-011` 用真实安装包完成设置页版本验收
  - 需求：REQ-037
  - 依赖：TEST-015
  - 文件：创建 `mac-app/qa/native-settings-version-20260811.png`；更新 `test-report.md`
  - 验证：Computer Use 打开设置页并读取“版本 0.1.5 (6)”，截图无敏感信息且在报告中内联
  - 结果：真实安装包 AX 树读取到“应用版本 0.1.5，构建 6”；截图仅含系统、诊断和权限状态，不含密钥或正文

## 2026-08-10 跨应用录音状态浮层修复

- [x] `SHARED-010` 固化独立非激活浮层、焦点、Space 与真实窗口验收契约
  - 需求：REQ-036
  - 依赖：用户反馈“前台语音输入时看不到语音处理弹窗”与现有主窗口内 Overlay 根因
  - 设计：`prd.md` 18、`interaction.md` 18、`tech.md` 18、`test.md` 13
  - 验证：显示、更新、隐藏、跨 Space、焦点保持、无重复浮层与真实 WindowServer 门禁均已定义
- [x] `TEST-012` 使用前台 TextEdit 记录 UI-043 修复前预期失败
  - 需求：REQ-036
  - 依赖：SHARED-010
  - 设计：`test.md` UI-043
  - 证据：Computer Use 可访问性窗口树、实际截图和命令/耗时/退出状态
  - 结果：`0.1.3 (4)` AX 树只有 `main` 主窗口；TextEdit 前台截图无独立录音浮层，符合预期失败
- [ ] `FE-024` 将录音面板迁移为独立非激活 `NSPanel`
  - 需求：REQ-036
  - 依赖：TEST-012
  - 文件：创建 `RecorderOverlayWindowController.swift`；修改 `VoiceInputApp.swift`、`ContentView.swift`
  - 验证：声流后台时浮层置顶但不抢焦点；主窗口内不重复；待命隐藏
- [ ] `TEST-013` 完成核心、Release、发布包和安装一致性回归
  - 需求：REQ-036
  - 依赖：FE-024
  - 文件：修改 `Info.plist`、`verify-release-app.sh`、`test-report.md`
- [ ] `INT-010` 用前台 TextEdit 完成 UI-043 真实窗口验收
  - 需求：REQ-036
  - 依赖：TEST-013
  - 证据：`mac-app/qa/native-global-recorder-overlay-20260810.png` 与报告内联图片
  - 验证：WindowServer、焦点保持、浮层可见和主窗口不前置均由 Computer Use 实测；全屏/多 Space 若不可安全自动化则保留人工门禁

## 2026-08-09 跨应用输入与 Fn 快捷键完善

- [x] `SHARED-009` 固化跨应用目标、写入降级、Fn 默认值与辅助功能权限契约
  - 需求：REQ-002、REQ-004、REQ-009、REQ-034、REQ-035
  - 依赖：用户本轮明确要求、现有全局监听实现与跨应用写入缺口
  - 设计：`prd.md` 17、`interaction.md` 17、`tech.md` 17、`test.md` 12
  - 文件：修改上述四个设计文件与本任务台账
  - 测试：UT-032、UI-041、UI-042
  - 验证：成功、AX 直写失败后的粘贴、目标失效后的剪贴板、安全字段和权限缺失均有可观察结果
- [x] `BE-014` 实现录音开始时目标捕获与完成后的跨应用文本写入
  - 需求：REQ-004、REQ-009、REQ-034
  - 依赖：SHARED-009
  - 设计：`tech.md` 17.2 至 17.4
  - 文件：创建 `mac-app/Sources/VoiceInput/CrossApplicationTextInputClient.swift`；修改 `ApplicationModel.swift`
  - 测试：UT-032、UI-042
  - 验证：优先 AX 直写，失败时定向 `Command+V`，目标失效时完整复制；取消/失败释放目标且不写入
- [x] `FE-023` 将全新默认快捷键改为 Fn，并补齐辅助功能真实状态与恢复入口
  - 需求：REQ-002、REQ-035
  - 依赖：SHARED-009
  - 设计：`interaction.md` 17、`tech.md` 17.2
  - 文件：修改 `ShortcutStateMachine.swift`、`GlobalHotKeyController.swift`、`ApplicationModel.swift`、`SettingsView.swift`、`RecorderPanel.swift`
  - 测试：UT-032、UI-041、UI-042
  - 验证：隔离偏好默认 Fn；普通组合继续 Carbon 全局生效；权限变化后重注册 Fn；无权限不显示虚假成功
- [x] `TEST-011` 实现 UT-032 并完成核心、Release 与发布包回归
  - 需求：REQ-002、REQ-004、REQ-034、REQ-035
  - 依赖：BE-014、FE-023
  - 设计：`test.md` 12
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`、`test-report.md`、`verify-release-app.sh`
  - 验证：先观察 UT-032 预期失败，再运行核心测试、Release 构建和发布包门禁
- [ ] `INT-009` 安装新版本并完成设置页与物理外部输入验收
  - 需求：REQ-034、REQ-035
  - 依赖：TEST-011
  - 设计：`test.md` UI-041、UI-042
  - 证据：真实设置页截图、外部文本框结果、辅助功能状态和明确的物理键盘门禁
  - 验证：可自动化部分使用 Computer Use；物理 Fn、麦克风或 TCC 未具备时记录阻塞，不推断通过
  - 当前：`0.1.3 (4)` 已安装且 UI-041 通过；本机真实 App 显示麦克风与辅助功能均未授权，Computer Use 不能发送系统级物理 Fn，因此 UI-042 保留为用户授权后的物理手工门禁。

## 2026-08-09 Qwen-ASR Text Frame 与会话验证修复

- [x] `SHARED-008` 固化 REQ-033 的 Text Frame、会话级验证、诊断与发布版本契约
  - 需求：REQ-033
  - 依赖：用户“Socket未连接”截图、四次正式日志、官方 Qwen-ASR 协议与三组最小真实探针
  - 设计：`prd.md` 16、`interaction.md` 16、`tech.md` 16、`test.md` 11
  - 文件：修改上述四个设计文件与本任务台账
  - 测试：UT-030、UT-031、API-001、UI-040
  - 验证：Binary Frame 稳定复现 POSIX 57/Close 1011；相同正文改为 Text Frame 后收到 `session.updated`
- [x] `BE-012` 将 Qwen-ASR 全部 JSON 事件改为 Text Frame，并把连接验证提升到 `session.updated`
  - 需求：REQ-033
  - 依赖：SHARED-008
  - 设计：`tech.md` 16
  - 文件：修改 `SpeechPipeline.swift`、`SpeechPipelineClients.swift`、`ModelConnectionValidator.swift`
  - 测试：UT-030、UT-031、API-001
  - 验证：真实端点不再发生 POSIX 57；验证器不把仅握手成功误报为“连接可用”
- [x] `BE-013` 增强 WebSocket 关闭与 POSIX 错误诊断
  - 需求：REQ-033
  - 依赖：BE-012
  - 设计：`tech.md` 16
  - 文件：修改 `SpeechPipelineClients.swift`、`ApplicationModel.swift`
  - 测试：UT-031、UI-040
  - 验证：日志只记录错误域/数字码、Close Code 与 reason 是否存在；用户收到可行动提示且无敏感正文
- [x] `TEST-010` 实现 Text Frame/会话门禁测试与可重复真实协议脚本
  - 需求：REQ-033
  - 依赖：BE-012、BE-013
  - 设计：`test.md` 11
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`；创建 `mac-app/scripts/verify-asr-realtime-protocol.swift`；更新 `test-report.md`
  - 验证：先观察 UT-030/UT-031 预期失败，再运行核心回归、API-001、Release 构建与发布包门禁
- [ ] `INT-008` 发布 `0.1.2 (3)` 并完成真实 App 语音链路验收
  - 需求：REQ-033
  - 依赖：TEST-010
  - 设计：`test.md` UI-040
  - 文件：修改 `Info.plist`、`verify-release-app.sh`；安装 `dist/VoiceInput.app`
  - 证据：安装/构建哈希、Computer Use 窗口、脱敏日志事件序列与历史结果
  - 验证：真实录音不出现“Socket未连接”；若物理快捷键或外部服务无法自动化，记录明确阻塞而非推断成功
  - 当前：`0.1.2 (3)` 已构建、安装；Computer Use 的真实 ASR 会话验证显示“连接可用”。完整录音因 macOS 显示“需要麦克风权限”而保留为用户授权后的手工门禁。

## 2026-08-09 单实例、真实结果与应用图标修复

- [x] `SHARED-007` 固化 REQ-030 至 REQ-032 的单实例、旧夹具隔离与图标交付契约
  - 需求：REQ-030、REQ-031、REQ-032
  - 依赖：用户 2026-08-09 缺陷截图、本机已安装/工作区二进制与正式历史只读诊断
  - 设计：`prd.md` 15、`interaction.md` 15、`tech.md` 15、`test.md` 10
  - 文件：修改上述四个设计文件与本任务台账
  - 测试：UT-029、UI-037、UI-038、UI-039
  - 验证：跨路径多实例、固定验收正文、只读历史隔离、发布版本和图标资源均有可观察门禁
- [x] `BE-011` 隔离旧版固定验收历史并收紧 QA 自动完成条件
  - 需求：REQ-031
  - 依赖：SHARED-007
  - 设计：`tech.md` 15
  - 文件：修改 `InputHistory.swift`、`ApplicationModel.swift`
  - 测试：UT-029、UI-038
  - 验证：UT-029 通过；正式历史 SHA-256、大小与修改时间在安装和 UI 验收后保持不变；已知固定正文不进入可见历史
- [x] `FE-021` 禁止跨路径多实例并移除主窗口自动抢焦点
  - 需求：REQ-030
  - 依赖：SHARED-007
  - 设计：`interaction.md` 15、`tech.md` 15
  - 文件：修改 `VoiceInputApp.swift`、`Resources/Info.plist`
  - 测试：UI-037
  - 验证：`dist` 与 `/Applications` 普通打开及 `open -n` 后只有 1 个进程；Computer Use 仅发现 1 个 `ID: main` 主窗口
- [x] `FE-022` 落地两色无渐变应用图标与发布资源
  - 需求：REQ-032
  - 依赖：SHARED-007
  - 设计：`interaction.md` 15
  - 文件：修改 `VoiceInputIcon.svg`、`VoiceInputIcon.png`、`build-app.sh`；生成 `VoiceInput.icns`
  - 测试：UI-039
  - 验证：发布包引用真实 `.icns`；脚本验证两色、无渐变和标准 macOS 图标尺寸；Finder 截图通过
- [x] `TEST-009` 实现 UT-029 与发布包验证脚本并完成 Release 回归
  - 需求：REQ-030、REQ-031、REQ-032
  - 依赖：BE-011、FE-021、FE-022
  - 设计：`test.md` 10
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`；创建 `mac-app/scripts/verify-release-app.sh`；更新 `test-report.md`
  - 验证：新增测试先因缺少 `LegacySyntheticHistoryPolicy` 编译失败；实现后 `99 通过，0 失败`，构建和发布包验证均通过
- [x] `INT-007` 安装当前发布包并完成单实例、历史与图标真实验收
  - 需求：REQ-030、REQ-031、REQ-032
  - 依赖：TEST-009
  - 设计：`test.md` UI-037 至 UI-039
  - 证据：进程清单、安装/构建 SHA-256、真实窗口、Finder/Spotlight 图标截图
  - 验证：`/Applications` 已更新为 `0.1.1 (2)`；安装/构建二进制 SHA-256 一致；正式历史与配置未被覆盖；麦克风未授权，因此未冒充执行云端正向 E2E

## 2026-08-07 实时 ASR 协议与诊断日志修复

- [x] `SHARED-006` 固化 REQ-028 至 REQ-029 的实时顺序、Qwen3 协议与脱敏日志契约
  - 需求：REQ-028、REQ-029
  - 依赖：用户 2026-08-07 故障反馈、阿里云官方 Qwen3 实时 ASR 协议
  - 设计：`prd.md` 14、`interaction.md` 14、`tech.md` 14、`test.md` 9
  - 文件：修改上述四个设计文件
  - 测试：UT-027、UT-028、UI-036
  - 验证：协议终点、请求头、会话门禁、串行改写与日志隐私均有明确契约
- [ ] `BE-009` 修正 Qwen3 实时 ASR 终点、请求头和 `session.updated` 音频门禁
  - 需求：REQ-028
  - 依赖：SHARED-006
  - 设计：`tech.md` 14
  - 文件：修改 `ModelValidationRequestBuilder.swift`、`SpeechPipeline.swift`、`SpeechPipelineClients.swift`、`ApplicationModel.swift`
  - 测试：UT-027
  - 验证：`session.update → session.updated → append* → commit → session.finish → session.finished → rewrite` 有序，旧终点定向迁移
- [ ] `BE-010` 增加轮转、脱敏、权限收紧的持久化诊断日志
  - 需求：REQ-029
  - 依赖：SHARED-006
  - 设计：`tech.md` 14
  - 文件：创建 `mac-app/Sources/VoiceInputCore/DiagnosticLog.swift`；修改 `SpeechPipelineClients.swift`、`ApplicationModel.swift`
  - 测试：UT-028
  - 验证：记录阶段/事件/耗时/错误类别，密钥、音频和正文不落盘
- [ ] `FE-020` 在设置页提供诊断日志路径和 Finder 入口
  - 需求：REQ-029
  - 依赖：BE-010
  - 设计：`interaction.md` 14
  - 文件：修改 `SettingsView.swift`、`ApplicationModel.swift`
  - 测试：UI-036
  - 验证：路径、隐私说明和可定位操作可见
- [ ] `TEST-008` 实现 UT-027、UT-028 并完成 Release 回归与打包
  - 需求：REQ-028、REQ-029
  - 依赖：BE-009、BE-010、FE-020
  - 设计：`test.md` 9
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`、`test-report.md`
  - 验证：`swift run -c release VoiceInputCoreTests`、`mac-app/scripts/build-app.sh`、日志脱敏扫描
- [ ] `INT-006` 安装后验收实时识别、改写串行顺序与诊断日志
  - 需求：REQ-028、REQ-029
  - 依赖：TEST-008
  - 设计：`test.md` UI-036
  - 证据：实际日志文件、设置页可观察状态与脱敏检查
  - 验证：不暴露真实 API Key 或转写正文；正向云端 E2E 需可用麦克风权限

## 2026-08-06 实时语音闭环与窗口修复

- [x] `SHARED-005` 固化 REQ-022 至 REQ-027 的产品、交互、技术和测试契约
- [x] `BE-007` 接入 PCM16 实时 ASR 会话、增量事件与最终转写
- [x] `BE-008` 接入动态改写、语法校验、原声降级并删除固定完成结果
- [x] `FE-018` 修复快捷键捕获/重注册并将主窗口改为单实例
- [x] `FE-019` 待命隐藏浮层、录音显示实时 ASR 文字和语法设置
- [x] `TEST-007` 完成 UT-022 至 UT-025、UI-032 至 UI-035、Release 构建与打包验证
- [x] `INT-005` 以 Computer Use 验收窗口数、快捷键、浮层可见性和动态结果

## 输入完成结果进入历史

### 共享工作

- [x] `SHARED-004` 固化成功结果、会话保留和本地历史契约
  - 需求：REQ-008、REQ-018、REQ-021
  - 依赖：用户 2026-08-05 缺陷反馈
  - 设计：`prd.md`、`interaction.md`、`tech.md`、`test.md`
  - 文件：修改上述四个设计文件
  - 测试：UT-021、UI-031
  - 验证：成功、取消、失败、关闭持久化、开启持久化和撤销均有可观察结果

### 后端实现

- [x] `BE-006` 增加本地历史结果模型与文件存储
  - 需求：REQ-008、REQ-021
  - 依赖：SHARED-004
  - 设计：`tech.md` 5、6.1
  - 文件：创建 `mac-app/Sources/VoiceInputCore/InputHistory.swift`；修改 `ApplicationModel.swift`、`AppModels.swift`
  - 测试：UT-021
  - 验证：倒序追加、重启恢复、指定撤销、`0700/0600` 权限与 QA 路径隔离

### 前端实现

- [x] `FE-017` 让完成结果立即刷新原生与 Web 历史页
  - 需求：REQ-018、REQ-021
  - 依赖：BE-006
  - 设计：`interaction.md` 4.13
  - 文件：修改 `HistoryView.swift`、`ApplicationModel.swift`、`prototype/src/App.jsx`
  - 测试：UI-031、`npm run test:ui`
  - 验证：空状态起步；完成后专用结果置顶；记录切换、复制、原声和撤销作用于当前项

### 测试实现

- [x] `TEST-006` 增加历史存储与完成刷新回归
  - 需求：REQ-021
  - 依赖：BE-006、FE-017
  - 设计：`test.md` UT-021、UI-031
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`、`prototype/tests/recorder-state.test.mjs`
  - 验证：预期失败证据、核心测试、Web UI 测试、Release 构建与隔离进程重启恢复

### 集成

- [ ] `INT-004` 安装并验收最终历史链路
  - 需求：REQ-021
  - 依赖：BE-006、FE-017、TEST-006
  - 设计：`test.md` UI-031
  - 证据：`mac-app/qa/native-history-completion.png` 与正式安装包可访问性树
  - 验证：完成结果可见、重启策略正确、取消失败不新增、正式配置与历史数据不被 QA 覆盖

## 本地模型配置、连接验证与录音浮层对齐

### 共享工作

- [x] `SHARED-003` 更新本地配置、真实验证和浮层对齐契约
  - 需求：REQ-003、REQ-013、REQ-020
  - 依赖：用户 2026-08-04 三项修正
  - 设计：`prd.md`、`interaction.md`、`tech.md`、`test.md`
  - 文件：修改上述四个设计文件
  - 测试：UT-017、UT-020、UI-029、UI-030
  - 验证：存储路径、权限、两类验证协议、状态失效规则和对齐网格均有可观察约定

### 后端实现

- [x] `BE-004` 用本地 JSON 配置文件替换 Keychain
  - 需求：REQ-020
  - 依赖：SHARED-003
  - 设计：`tech.md` 第 3、5、6 节
  - 文件：创建 `LocalModelConfigurationStore.swift`；删除 `CredentialStore.swift`；修改 `ApplicationModel.swift`
  - 测试：UT-017、UI-029
  - 验证：生产路径固定、原子保存、目录 `0700`、文件 `0600`、重启恢复且不产生系统授权弹窗
- [x] `BE-005` 实现 ASR WebSocket 与改写 HTTP 真实连接验证
  - 需求：REQ-020
  - 依赖：BE-004
  - 设计：`tech.md` 第 4、6 节
  - 文件：创建 `ModelConnectionValidator.swift`；修改 `ApplicationModel.swift`
  - 测试：UT-020、UI-030
  - 验证：每阶段独立验证、支持超时、错误脱敏，编辑配置后旧结果失效

### 前端实现

- [x] `FE-015` 增加配置文件位置与两阶段验证状态
  - 需求：REQ-013、REQ-020
  - 依赖：BE-004、BE-005
  - 设计：`interaction.md` 4.11
  - 文件：修改 `SettingsView.swift`
  - 测试：UI-029、UI-030
  - 验证：保存、验证中、可用、失败、重试、移除和 Finder 入口完整
- [x] `FE-016` 修复录音浮层共享网格对齐
  - 需求：REQ-003、REQ-019
  - 依赖：SHARED-003
  - 设计：`interaction.md` 4.12、8.1
  - 文件：修改 `RecorderPanel.swift`、`LiveWaveform.swift`
  - 测试：UI-030
  - 验证：外框仍为 `410 × 89`，上下边距一致，所有状态的图标、文字、尾部列不跳动

### 测试实现

- [x] `TEST-005` 扩展配置文件与验证请求确定性测试
  - 需求：REQ-020
  - 依赖：BE-004、BE-005
  - 设计：`test.md` UT-017、UT-020
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 验证：新增用例先按预期失败，完成后 `swift run -c release VoiceInputCoreTests` 全部通过

### 集成

- [x] `INT-003` 使用 Computer Use 验收保存、验证与对齐
  - 需求：REQ-003、REQ-013、REQ-020
  - 依赖：BE-004、BE-005、FE-015、FE-016、TEST-005
  - 设计：`test.md` UI-029、UI-030
  - 证据：真实 App 可访问性树、临时配置文件权限和 `mac-app/qa/native-*.png`
  - 验证：无 Keychain 弹窗；验证按钮发起真实请求并给出反馈；录音浮层对齐截图通过
  - 结果：52/52 核心测试通过；隔离配置文件目录/文件权限分别为 `0700`/`0600`；ASR 与改写使用无敏感测试密钥得到真实鉴权失败；编辑 ASR 配置后旧结果立即回到“尚未验证”；正式安装版设置页截图无 Keychain 弹窗

## 原生 Mac App 原型功能还原与连接配置（历史实现，模型凭证部分已由 BE-004 替换）

### 共享工作

- [x] `SHARED-002` 固化原型还原、真实声纹与模型连接配置契约
  - 需求：REQ-018、REQ-019、REQ-020
  - 依赖：用户 2026-08-04 明确要求继续构建
  - 设计：`prd.md`、`interaction.md`、`tech.md`、`test.md`
  - 文件：修改上述四个设计文件
  - 测试：UT-017 至 UT-019、UI-027 至 UI-029
  - 验证：每个新增需求均有可观察验收场景、数据边界和清理规则

### 后端实现

- [x] `BE-001` 实现公开模型端点配置与 Keychain 凭证边界
  - 需求：REQ-020
  - 依赖：SHARED-002
  - 设计：`tech.md` 第 4、5、6 节
  - 文件：创建 `mac-app/Sources/VoiceInputCore/ModelEndpointConfiguration.swift`、`mac-app/Sources/VoiceInput/CredentialStore.swift`；修改 `ApplicationModel.swift`
  - 测试：UT-017、UI-029
  - 验证：非法 URL 不保存，API Key 不进入 `UserDefaults`，两阶段可独立更新和删除
- [x] `BE-002` 实现模式、词典、历史偏好与最近一次结果状态
  - 需求：REQ-018
  - 依赖：SHARED-002
  - 设计：`tech.md` 第 3、5 节
  - 文件：创建 `mac-app/Sources/VoiceInputCore/ProductPreferences.swift`；修改 `ApplicationModel.swift`
  - 测试：UT-018、UI-027
  - 验证：模式、词典、完整历史独立持久化；复制、撤销和恢复只作用于当前结果
- [x] `BE-003` 实现感知音量归一化与固定长度声纹缓冲
  - 需求：REQ-019
  - 依赖：SHARED-002
  - 设计：`interaction.md` 4.10、`tech.md` 第 3、6 节
  - 文件：创建 `mac-app/Sources/VoiceInputCore/Waveform.swift`；修改 `AudioRecorder.swift`、`ApplicationModel.swift`
  - 测试：UT-019、UI-028
  - 验证：高音量映射高于低音量，时间序列滚动，停止/取消后清空

### 前端实现

- [x] `FE-012` 还原模式、个人词典和历史页面全部操作
  - 需求：REQ-018
  - 依赖：BE-002
  - 设计：`interaction.md` 4.2、4.3、4.9
  - 文件：创建 `ModesView.swift`、`DictionaryView.swift`、`HistoryView.swift`；修改 `ContentView.swift`、`HomeView.swift`
  - 测试：UI-027
  - 验证：五页导航和原型可见操作全部可用，录音浮层跨页保持
- [x] `FE-013` 在统一录音浮层接入动态声纹
  - 需求：REQ-003、REQ-019
  - 依赖：BE-003
  - 设计：`interaction.md` 4.10、8.1
  - 文件：创建 `LiveWaveform.swift`；修改 `RecorderPanel.swift`、`ContentView.swift`
  - 测试：UI-028
  - 验证：32 根柱反映不同时间样本，面板仍为 `410 × 89` 且无退出按钮
- [x] `FE-014` 完善两阶段 Base URL 与 API Key 设置界面
  - 需求：REQ-013、REQ-020
  - 依赖：BE-001
  - 设计：`interaction.md` 4.4、4.11
  - 文件：修改 `SettingsView.swift`
  - 测试：UI-029
  - 验证：URL 错误、密钥缺失、已保存、覆盖和移除状态完整，密钥永不回显

### 测试实现

- [x] `TEST-003` 扩展原生核心确定性测试
  - 需求：REQ-018、REQ-019、REQ-020
  - 依赖：BE-001、BE-002、BE-003
  - 设计：`test.md` UT-017 至 UT-019
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 验证：`swift run -c release VoiceInputCoreTests` 全部通过且测试数增加
- [x] `TEST-004` 执行 Release 构建、包体和启动回归
  - 需求：REQ-017、REQ-018、REQ-019、REQ-020
  - 依赖：FE-012、FE-013、FE-014、TEST-003
  - 设计：`test.md` UI-025、UI-026
  - 文件：更新 `mac-app/qa/` 与 `test-report.md`
  - 验证：构建、签名、Info.plist、包体与三次启动性能继续通过

### 集成

- [x] `INT-002` 使用 Computer Use 验收五页、动态声纹和安全模型配置
  - 需求：REQ-018、REQ-019、REQ-020
  - 依赖：全部 BE、FE、TEST 新任务
  - 设计：`test.md` UI-027 至 UI-029
  - 证据：真实 App 可访问性树与 `mac-app/qa/native-*.jpeg`
  - 验证：逐项操作、重启持久化和清理测试值，不用源码检查替代 UI 证据
  - 结果：当时 UI-027、UI-028、UI-029 全部通过；其中 Keychain 路径现已废止，当前验收以 INT-003 的本地 JSON 配置和真实连接验证为准

## 原生 Mac App 交付

### 共享工作

- [x] `SHARED-001` 补齐原生客户端产品、交互、技术与测试契约
  - 需求：REQ-013、REQ-014、REQ-015、REQ-016、REQ-017
  - 依赖：用户 2026-08-04 提供的 Mac App 目标
  - 设计：`prd.md`、`interaction.md`、`tech.md`、`test.md`
  - 文件：修改 `prd.md`、`interaction.md`；创建 `tech.md`、`test.md`
  - 验证：文档不存在 `TODO` / `TBD`，每项新增需求有验收场景和测试映射

### 前端实现

- [x] `FE-007` 创建轻量原生 SwiftUI App 与可签名 `.app` 构建脚本
  - 需求：REQ-017
  - 依赖：SHARED-001
  - 设计：`tech.md` 第 2、3、7 节
  - 文件：创建 `mac-app/Package.swift`、`mac-app/Sources/`、`mac-app/Resources/Info.plist`、`mac-app/scripts/build-app.sh`
  - 测试：UI-025、UI-026
  - 验证：`swift build -c release`、`codesign --verify --deep --strict`
- [x] `FE-008` 实现双模型配置和持久化
  - 需求：REQ-013
  - 依赖：FE-007
  - 设计：`interaction.md` 4.4、`tech.md` 第 5 节
  - 文件：创建模型配置 Store、Settings 页面
  - 测试：UT-013、UI-021
  - 验证：独立修改、保存、重启加载
- [x] `FE-009` 实现麦克风授权检测和真实录音门禁
  - 需求：REQ-001、REQ-016
  - 依赖：FE-007
  - 设计：`interaction.md` 4.6、`tech.md` 第 6 节
  - 文件：创建权限 Client、录音器、主页权限卡
  - 测试：UT-016、UI-023
  - 验证：未授权不进入录音，授权后按需初始化音频引擎
- [x] `FE-010` 实现开机自启真实状态和恢复入口
  - 需求：REQ-015
  - 依赖：FE-007
  - 设计：`interaction.md` 4.7、`tech.md` 第 4、6 节
  - 文件：创建 `LaunchAtLoginClient`、设置页系统分组
  - 测试：UT-015、UI-022
  - 验证：注册、注销、需确认和错误状态不伪装
- [x] `FE-011` 实现可配置全局快捷键与两种触发方式
  - 需求：REQ-002、REQ-014
  - 依赖：FE-007、FE-009
  - 设计：`interaction.md` 4.5、`tech.md` 第 3、4 节
  - 文件：创建 Carbon 热键适配层和快捷键捕获 Sheet
  - 测试：UT-014、UI-024
  - 验证：保存后重注册，按住/切换状态机正确，`Esc` 取消

### 测试实现

- [x] `TEST-001` 实现原生核心单元测试
  - 需求：REQ-013、REQ-014、REQ-015、REQ-016
  - 依赖：FE-008、FE-009、FE-010、FE-011
  - 设计：`test.md` UT-013 至 UT-016
  - 文件：创建 `mac-app/Tests/VoiceInputCoreTests/`
  - 验证：`swift run VoiceInputCoreTests`（当前 Command Line Tools 不包含 `XCTest` / `Testing` 模块，使用仓库内确定性测试运行器）
- [x] `TEST-002` 实现构建与启动性能测量
  - 需求：REQ-017
  - 依赖：FE-007
  - 设计：`test.md` UI-025、UI-026
  - 文件：创建 `mac-app/scripts/measure-launch.sh`、`mac-app/qa/`
  - 验证：三次进程出现 `<1.0s`、窗口可交互 `<2.0s`、包体 `<15MB`

### 集成

- [x] `INT-001` 使用 Computer Use 验收真实 Mac App
  - 需求：REQ-013、REQ-014、REQ-015、REQ-016、REQ-017
  - 依赖：全部 FE 与 TEST 任务
  - 设计：`test.md` UI-021 至 UI-025
  - 证据：真实 App 可访问性树、截图、登录项恢复记录、测试报告
  - 验证：逐需求形成通过/失败结论，不以源码检查代替 UI 结果
  - 结果：UI-021 至 UI-025 全部通过；详细证据见 `test-report.md` 与 `mac-app/qa/`

## FE-001 隐藏轻量改写过程状态

- 状态：已完成
- 依赖：已批准的 `prd.md`、已更新的 `interaction.md`
- 覆盖需求：REQ-003、REQ-005、REQ-012
- 变更范围：`prototype/src/App.jsx`、`prototype/src/styles.css`、交互测试与浏览器验证

### 交互场景

- UI-001：原型源码和录音胶囊不再出现“正在轻量改写”或独立 `rewriting` 状态。
- UI-002：用户结束录音后进入“正在识别”，处理完成后直接进入“已输入”。
- UI-003：隐藏过程说明不影响轻量改写结果、原声恢复和改写失败降级的产品约定。

### 验证

- `npm run test:ui`：2 项通过，确认不存在“正在轻量改写”和独立 `rewriting` 状态。
- 应用内浏览器：通过；录音 → 正在识别 → 已输入，三个检查点均未出现“正在轻量改写”。
- `npm run build`：通过。
- `npm run test:sites`：4 项通过。

## FE-003 缩小录音浮层

- 状态：已完成
- 依赖：用户提供的当前录音态截图、已更新的 `interaction.md`
- 覆盖需求：REQ-002、REQ-003
- 变更范围：`prototype/src/styles.css`、`prototype/src/App.jsx`、交互测试与设计 QA

### 交互场景

- UI-007：录音面板从约 `820 × 178` 缩小到约 `410 × 89`，占用面积为上一版的 `1/4`。
- UI-008：缩小后仍完整显示波形、时长、“松开 Fn 结束 · Esc 取消”，且不恢复独立退出按钮。
- UI-009：点击结束和 `Esc` 取消行为保持不变。

### 验证

- `npm run test:ui`：4 项通过，录音面板渲染尺寸为 `410 × 91`（含边框），面积约为上一版的 `1/4`。
- 浏览器录音状态与同画面对照通过；证据为 `prototype/qa/recording-quarter-final.png` 与 `prototype/qa/recording-quarter-comparison-final.png`。
- 点击结束、`Esc` 取消、统一处理和成功状态保持可用，控制台无 error。

## FE-004 统一状态容器并补齐双模型配置

- 状态：已完成
- 依赖：用户 2026-08-03 明确要求、已更新并批准的 `prd.md` 与 `interaction.md`
- 覆盖需求：REQ-003、REQ-008、REQ-012、REQ-013
- 变更范围：`prototype/src/App.jsx`、`prototype/src/styles.css`、交互测试与设计 QA

### 交互场景

- UI-010：待命、监听、统一处理、成功和取消使用同一个 `410 × 89` 浅灰容器，只替换内部状态内容。
- UI-011：设置页显示“阶段 1 · ASR 模型”和“阶段 2 · 改写模型”，选择器互相独立。
- UI-012：默认 ASR 为 `qwen3-asr-flash-realtime`，默认改写为 `qwen-plus`；保存后 Toast 确认并同步录音面板模型摘要。
- UI-013：不得恢复独立“正在轻量改写”状态或退出按钮；点击结束与 `Esc` 取消保持可用。

### 验证

- `npm run test:ui`：6 项通过；覆盖统一状态容器、双模型配置、无独立改写过程及无退出按钮。
- 应用内浏览器：待命、监听、处理、成功、取消五种状态实测均为 `410 × 91`（含边框）。
- 模型配置交互：仅将改写模型切换为 `qwen-flash` 时，ASR 保持 `qwen3-asr-flash-realtime`；保存 Toast 与录音面板摘要同步更新，复验后恢复默认 `qwen-plus`。
- 视觉证据：`prototype/qa/unified-recorder-comparison.png`、`prototype/qa/model-settings-final.png`；设计 QA 最终结果为 `passed`。
- `npm run build`：通过；`npm run test:sites`：4 项通过；浏览器控制台无 error 或 warning。

## FE-005 限定模型配置只在设置页展示

- 状态：已完成
- 依赖：用户 2026-08-04 对模型配置展示边界的明确修正
- 覆盖需求：REQ-003、REQ-013
- 变更范围：`prototype/src/App.jsx`、`prototype/src/styles.css`、交互测试与浏览器验证

### 交互场景

- UI-014：设置页继续提供独立的 ASR 与改写模型选择、模型 ID 和保存反馈。
- UI-015：待命、录音、处理、成功和取消浮层不得展示模型名称、供应商、模型 ID 或模型链路。
- UI-016：浮层底部以“随时可以开始”“请稍候”“已写入”“未写入”等操作状态替代模型摘要，录音态仍显示时长和快捷键。

### 验证

- `npm run test:ui`：7 项通过；新增断言确认 `RecorderCapsule` 不接收模型参数，也不渲染模型名称、模型 ID 或链路。
- 应用内浏览器：待命、录音、处理、成功、取消五种状态均为 `410 × 91`；可见文案分别只包含状态、时长、快捷键和操作反馈。
- 设置页回归：仍显示“阶段 1 · ASR 模型”和“阶段 2 · 改写模型”，模型选择与保存能力不受影响。
- 视觉证据：`prototype/qa/model-settings-recorder-clean.png`；设置页展示双模型配置，底部待命浮层仅显示“随时可以开始 / Fn 开始”。
- `npm run build`：通过；`npm run test:sites`：4 项通过；浏览器控制台无 error 或 warning。

## FE-006 支持录音快捷键设置

- 状态：已完成
- 依赖：用户 2026-08-04 明确要求支持快捷键设置
- 覆盖需求：REQ-002、REQ-014
- 变更范围：`prototype/src/App.jsx`、`prototype/src/styles.css`、交互测试与浏览器验证

### 交互场景

- UI-017：设置页显示当前快捷键、“更改”操作和“按住说话 / 按键切换”触发方式选择。
- UI-018：快捷键对话框捕获有效组合键，`Esc` 或“取消”保留原值，无有效组合时禁用保存。
- UI-019：保存后主页与录音浮层同步新快捷键提示，并显示成功 Toast。
- UI-020：新快捷键在“按住说话”模式下按下开始、松开结束，在“按键切换”模式下两次按下完成开始和结束。

### 验证

- `npm run test:ui`：9 项通过；覆盖快捷键捕获、触发方式选择、主页与录音浮层提示同步，以及录音状态驱动。
- 应用内浏览器：成功录制并保存 `Control + Shift + Space`；保存 Toast、设置页、主页和录音浮层同步更新。
- “按键切换”模式实测：第一次按下进入录音，第二次按下进入统一处理；录音浮层显示“再按 Control + Shift + Space 结束”。
- `Esc` 取消快捷键修改后保留原值；无有效组合时“保存快捷键”保持禁用。
- 视觉检查通过：快捷键弹窗为紧凑 macOS 式对话框，长组合键在设置页和 `410 × 91` 录音浮层内均完整显示。
- `npm run build`：通过；`npm run test:sites`：4 项通过。

## FE-002 精简录音浮层

- 状态：已完成
- 依赖：用户提供的录音态截图、已更新的 `interaction.md`
- 覆盖需求：REQ-002、REQ-003
- 变更范围：`prototype/src/App.jsx`、`prototype/src/styles.css`、交互测试与设计 QA

### 交互场景

- UI-004：正在录音时不显示独立退出、关闭或 `×` 按钮。
- UI-005：录音态使用浅灰宽面板和横向波形，说明压缩为“松开 Fn 结束 · Esc 取消”。
- UI-006：点击录音面板仍可模拟结束录音；按 `Esc` 仍可取消并进入已取消状态。

### 验证

- `npm run test:ui`：3 项通过，覆盖退出按钮移除、简洁说明和录音状态链路。
- 同画面视觉对照：通过；证据为 `prototype/qa/recording-comparison-v2.png`，设计 QA 最终结果为 `passed`。
- 应用内浏览器：通过；开始、点击结束、`Esc` 取消、统一识别和成功状态均完成实测，控制台无 error。
- `1280 × 720` 低高度复验：通过；录音面板完整可见。
- `npm run build`：通过。
- `npm run test:sites`：4 项通过。
