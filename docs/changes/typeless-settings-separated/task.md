---
change_id: typeless-settings-separated
status: 实现完成，原生点击验收待完成
updated_at: 2026-11-05
---

# 原生实现任务

## 共享工作
- [x] SHARED-01 核对已安装源码并隔离工作区。REQ-001..010；依赖无；参考 tech.md；复制 0.1.70 四个改动及批准设计，保护原工作区。验证版本、签名、Git 基线。
- [x] SHARED-02 扩展日级用量与历史期限。REQ-008/009；依赖 SHARED-01；修改 ModelUsage、InputHistory、ProductPreferences；新增核心测试；验证 CORE-01 / STORE-01。

## 前端实现
- [x] FE-01 日常导航、独立设置、状态栏单击与原生菜单。REQ-001/002/003/004/006/010；依赖 SHARED-01；修改 ApplicationModel、ContentView、VoiceInputApp、SettingsView；新增状态栏与关于组件；验证 NAV-01 / MIC-01 / UI-01。
- [x] FE-02 恢复批准主页，独立统计和日期分组历史，不提供翻译。REQ-005/008/009；依赖 SHARED-02；修改 HomeView、HistoryView、DailyModelUsageView，新增 StatisticsView；验证 CORE-01 / UI-02。

## 测试实现
- [x] TEST-01 核心回归、三个月边界、跨时区、过期清理与磁盘重载。REQ-008/009；依赖 SHARED-02；新增 UsageHistoryRetentionTests.swift；命令 swift run --package-path mac-app -c release VoiceInputCoreTests。
- [x] TEST-02 Core Audio 真实枚举解析，菜单/设置共享选择回归。REQ-010；依赖 FE-01；命令 zsh mac-app/scripts/test-microphone-devices.sh 与 test-microphone-settings.sh；不录音、不修改系统默认设备。
- [ ] TEST-03 原生 UI 主页、统计、设置关闭、状态栏单击、版本、浅深色与窗口缩放。REQ-001..010；依赖 FE-01/02；Computer Use 截图写入 evidence-native，无法后台操作的项目明确待验收。

## 集成
- [ ] INT-01 固定签名 Release、0.1.71 (71)、ZIP、同构建安装、自动后台重启、三份二进制哈希。依赖 TEST-01/02；修改 Info.plist 与验证脚本，执行 signing-policy/build/verify 与 ZIP 检查。
- [ ] INT-02 验收报告与 GitHub 同步。依赖必需测试和发布门禁通过；只提交本任务文件，任何必需 UI 阻塞如实记录，不以预览替代。

## 当前交付状态

0.1.71 (71) 已签名、打包、安装并自动后台重启；481 项核心测试、31 项麦克风可控回归、真实 Core Audio 枚举通过。真实主页已读取和截图。TEST-03 尚缺原生点击能力；INT-01 仅剩系统页真实版本验收，INT-02 因门禁未推送。详情与证据见 test-report.md。
