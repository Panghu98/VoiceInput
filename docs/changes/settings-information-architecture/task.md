---
change_id: settings-information-architecture
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 已完成
updated_at: 2026-08-12
---

# 设置页信息架构重排任务账本

## 前端实现

- [x] `FE-001` 建立设置分类模型与二级导航
  - 需求：REQ-001、REQ-003
  - 修改：`mac-app/Sources/VoiceInputCore/SettingsPage.swift`、`mac-app/Sources/VoiceInput/ApplicationModel.swift`、`mac-app/Sources/VoiceInput/SettingsView.swift`
  - 验证：固定五分类、选中态、`⌘1…⌘5` 键盘路径、窄宽垂直模型卡与草稿连续性均通过

- [x] `FE-002` 重排全部设置并把版本与诊断迁入关于
  - 需求：REQ-001、REQ-002、REQ-004
  - 修改：`mac-app/Sources/VoiceInput/SettingsView.swift`
  - 验证：“关于”显示 `0.1.13 (14)` 和诊断入口；“系统与权限”仅展示登录项与权限；Finder 选中 `voice-input.log`

## 测试实现

- [x] `TEST-001` 建立设置分类单元测试与预期失败基线
  - 需求：REQ-001、REQ-003
  - 修改：`mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 结果：实现前仅因 `SettingsPage` 不存在而失败；最终 `159 通过，0 失败`

- [x] `TEST-002` 用 Computer Use 验证真实安装包并保留截图
  - 需求：REQ-001、REQ-002、REQ-003、REQ-004
  - 报告：`docs/changes/settings-information-architecture/test-report.md`
  - 证据：`mac-app/qa/settings-ia-categories-20260812.png`、`mac-app/qa/settings-ia-about-diagnostics-20260812.png`、`mac-app/qa/settings-ia-release-version-20260812.png`
  - 结果：五分类、键盘切换、状态连续性、关于版本、系统归类和 Finder 诊断入口全部通过；截图已内联且不含敏感正文

## 集成

- [x] `INT-001` 递增版本并构建、压缩、安装同一 Release App
  - 需求：REQ-002、REQ-004
  - 修改：`mac-app/Resources/Info.plist`、`mac-app/scripts/verify-release-app.sh`
  - 生成：`mac-app/dist/VoiceInput.app`、`mac-app/dist/VoiceInput-0.1.13-arm64-20260812.zip`、`/Applications/VoiceInput.app`
  - 结果：版本 `0.1.13 (14)`；核心测试、稳定签名、Release 构建、发布验证、ZIP 完整性和安装均通过
  - 一致性：dist 与安装主二进制 SHA-256 均为 `7d80ff77641d20f5c003e39b46ea7dea7f15a0eb3b6b697d65e22e589c5d4104`

## 当前状态

- 所有批准任务与验收门禁已完成。
- 剩余阻塞：无。
