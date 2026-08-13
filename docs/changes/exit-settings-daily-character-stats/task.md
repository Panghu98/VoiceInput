---
change_id: exit-settings-daily-character-stats
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 验收受阻
updated_at: 2026-08-13
---

# Esc 取消、设置可读性与每日字符统计实施任务

## 共享工作

- [x] **SHARED-001 建立每日字符计数与日期契约**
  - 需求：REQ-003、REQ-004。
  - 依赖：无。
  - 设计：`tech.md` 第 3、4、5 节；`test.md` UT-046、UT-047、API-001。
  - 文件：新建 `mac-app/Sources/VoiceInputCore/DailyCharacterStatistics.swift`；修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`。
  - 验证：先确认新增测试因类型不存在而失败，再运行 `swift run --package-path mac-app -c release VoiceInputCoreTests` 通过。

- [x] **SHARED-002 建立 Esc 取消资格契约**
  - 需求：REQ-001。
  - 依赖：无。
  - 设计：`tech.md` 第 4.3、6.3 节；`test.md` UT-048。
  - 文件：新建 `mac-app/Sources/VoiceInputCore/RecordingEscapeCancellation.swift`；修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`。
  - 验证：先确认 UT-048 因策略类型不存在而失败；实现后核心测试通过。

## 后端实施

- [x] **BE-001 实现本地每日聚合存储**
  - 需求：REQ-003、REQ-004。
  - 依赖：SHARED-001。
  - 设计：`tech.md` 第 4.1、4.2、5 节。
  - 文件：完成 `DailyCharacterStatistics.swift` 的 JSON、原子写入、权限、错误和 QA 路径。
  - 测试：UT-047、API-001。
  - 验证：核心测试覆盖缺失、同日、跨日、重启、权限、无效结构、未知版本、溢出和路径限制。

- [x] **BE-002 接入真实完成管线并保留安全退出兼容**
  - 需求：REQ-003、REQ-004。
  - 依赖：BE-001。
  - 设计：`tech.md` 第 4.3、6.1、6.2、6.3 节。
  - 文件：修改 `mac-app/Sources/VoiceInput/ApplicationModel.swift`、`mac-app/Sources/VoiceInput/VoiceInputApp.swift`。
  - 测试：UT-046、UI-001、UI-002、UI-003、UI-005。
  - 验证：生产完成只计数一次；QA / 演示不计；待机和录音中退出结束进程；应用菜单退出回归。

- [x] **BE-003 在录音生命周期内监听本地与全局 Esc**
  - 需求：REQ-001。
  - 依赖：SHARED-002。
  - 设计：`tech.md` 第 3、4.3、6.3、7 节。
  - 文件：新建 `mac-app/Sources/VoiceInput/RecordingEscapeMonitor.swift`；修改 `mac-app/Sources/VoiceInput/ApplicationModel.swift`。
  - 测试：UT-048、UI-001、UI-003。
  - 验证：仅 `.recording` 安装监听；首次 Esc 复用 `cancelRecording()`；完成、取消、失败和退出都移除监听。

## 前端实施

- [x] **FE-001 在主页展示今日生成字符数**
  - 需求：REQ-003、REQ-004。
  - 依赖：BE-002。
  - 设计：`interaction.md` 第 3、5、6、7、8.2、9 节。
  - 文件：修改 `mac-app/Sources/VoiceInput/HomeView.swift`。
  - 测试：UI-005。
  - 验证：四张指标卡无溢出，显示 `0 字` / 本地化正数，具有完整可访问性标签。

- [x] **FE-002 提升设置五分类文字可读性**
  - 需求：REQ-002。
  - 依赖：无。
  - 设计：`interaction.md` 第 8.1、9、10 节。
  - 文件：修改 `mac-app/Sources/VoiceInput/SettingsView.swift`。
  - 测试：UI-004。
  - 验证：设置页不再用 `.caption2` 承载正文；五分类最小窗口无裁切、重叠或水平溢出。

- [x] **FE-003 去除录音浮层重复提示与计时**
  - 需求：REQ-001。
  - 依赖：无。
  - 设计：`interaction.md` 第 5、6、7、9 节。
  - 文件：修改 `mac-app/Sources/VoiceInput/RecorderPanel.swift`。
  - 测试：UI-002。
  - 验证：无实时正文时标题为“正在听”、正文为“请开始说话”；结束 / 取消提示与计时各视觉展示一次；可访问性提示仍包含操作方式。

## 测试实施

- [x] **TEST-001 实现并执行自动化与真实模型回归**
  - 需求：REQ-003、REQ-004。
  - 依赖：SHARED-001、BE-001、BE-002。
  - 设计：`test.md` UT-046、UT-047、API-001、API-002。
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`；更新 `docs/changes/exit-settings-daily-character-stats/test-report.md`。
  - 验证：核心测试完整通过；执行 `VoiceInputRewriteIntegrationTests` 真实 qwen-flash 格式化用例并记录脱敏结果与耗时。

- [x] **TEST-002 执行 0.1.14 设置、统计与发布包 Computer Use 验收**
  - 需求：REQ-002、REQ-003、REQ-004。
  - 依赖：BE-002、FE-001、FE-002、INT-001 的安装步骤。
  - 设计：`test.md` UI-004 至 UI-006。
  - 文件：生成 `mac-app/qa/daily-stats-*.png`、`mac-app/qa/settings-readable-*.png`、`mac-app/qa/quit-*.png`；更新 `test-report.md` 并内联图片。
  - 验证：正式包的设置字号、每日统计、真实语音、重启、版本与发布一致性已有可渲染证据。

- [ ] **TEST-003 执行 Esc 修复自动化与正式包 UI 验收**
  - 需求：REQ-001、REQ-003。
  - 依赖：SHARED-002、BE-003、FE-003、INT-002 的安装步骤。
  - 设计：`test.md` UT-048、UI-001、UI-002、UI-003。
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`；生成 `mac-app/qa/esc-cancel-*.jpg`；更新 `test-report.md` 并内联图片。
  - 验证：0.1.14 旧包在 Finder 前台按 Esc 后仍录音；新正式包同一路径取消并保持统计 / 历史不变；浮层提示和计时各只出现一次；待机 Esc 无副作用。
  - 阻塞：Computer Use 的 `press_key` 只能向指定 App 发送按键，明确不能调用全局快捷键；因此新包的 VoiceInput 目标 Esc、取消反馈、统计不变与浮层去重已通过，但“Finder 前台时用户物理按 Esc”仍需用户手工确认。

## 集成

- [x] **INT-001 升版、构建、签名、ZIP 和同构建安装**
  - 需求：REQ-001、REQ-002、REQ-003、REQ-004。
  - 依赖：BE-002、FE-001、FE-002、TEST-001。
  - 设计：`prd.md` 第 4、9 节；`test.md` UI-006。
  - 文件：修改 `mac-app/Resources/Info.plist`、`mac-app/scripts/verify-release-app.sh`；生成 `mac-app/dist/VoiceInput.app` 与 `mac-app/dist/VoiceInput-0.1.14-arm64-20260813.zip`；安装 `/Applications/VoiceInput.app`。
  - 验证：核心回归、`./mac-app/scripts/build-app.sh`、`./mac-app/scripts/verify-release-app.sh`（dist 与安装包）、ZIP 完整性、版本四方一致、主二进制 SHA-256 一致。

- [x] **INT-002 发布 Esc 修正版 0.1.15 (16)**
  - 需求：REQ-001、REQ-002、REQ-003、REQ-004。
  - 依赖：BE-003、FE-003、TEST-003 自动化部分。
  - 设计：`prd.md` 第 4、9 节；`test.md` UI-006。
  - 文件：修改 `mac-app/Resources/Info.plist`、`mac-app/scripts/verify-release-app.sh`；生成 `mac-app/dist/VoiceInput.app` 与 `mac-app/dist/VoiceInput-0.1.15-arm64-20260813.zip`；安装 `/Applications/VoiceInput.app`。
  - 验证：重新执行核心测试、真实改写回归、Release 构建、dist / 安装包发布验证、ZIP 完整性、版本四方一致与主二进制 SHA-256 一致。
