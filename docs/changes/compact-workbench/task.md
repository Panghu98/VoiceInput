---
change_id: compact-workbench
status: 已安装，真实界面待验收
updated_at: 2026-11-08
---

# 实现任务

## 共享工作

- [x] SHARED-01：REQ-001/008；按 interaction.md 新建 WorkbenchLayout 并更新尺寸与字体；基线核心测试，验证 swift build。
- [x] SHARED-02：REQ-005；修改 InputHistoryEntry、SpeechResultFactory，新增组合筛选；依赖无；UT-301–304 验证兼容与真实文件持久化。

## 前端实现

- [ ] FE-01：REQ-001/002/003；修改主窗口、主页、统计与图表；依赖 SHARED-01；UI-01/02/07，原生离屏渲染及真实窗口检查。
- [ ] FE-02：REQ-004/005；修改词典和历史；依赖 SHARED-02；UT-302/304、UI-03/04。
- [ ] FE-03：REQ-006/007；修改设置面板、设置分组及关于；依赖 SHARED-01；UI-05/06/07/08，导入导出和长模型代码不裁切。

## 测试实现

- [x] TEST-01：REQ-004/005；修改 VoiceInputCoreTests，执行 `swift run --package-path mac-app VoiceInputCoreTests`，先记录缺失行为再验证实现；UT-301–304。
- [ ] TEST-02：REQ-001–007；原生组件离屏渲染、现有设备测试；真实点击不能确认后台时明确阻塞；证据写入 evidence；UI-01–07、INT-02。

## 集成

- [x] INT-01：REQ-008；修改 Info.plist 与 verify-release-app 期望值；构建、签名、ZIP、安装及哈希一致；REL-01。
- [x] INT-02：所有需求；新建 test-report.md，记录输入、环境、命令、耗时、结果、截图和未验收项；UI-08 阻塞时不声称全部完成，不推送或发 PR。

## 当前结果

实现和发布安装已完成，523 项核心测试通过，23 张原生离屏图已生成，主要页面及边界样例已审阅。FE-01/02/03 的代码已实现；复选框保留未完成表示真实交互验收尚未通过。TEST-02 的离屏部分通过，Computer Use 部分因 Mac 锁屏及后台输入能力未确认而阻塞。详见 test-report.md。
