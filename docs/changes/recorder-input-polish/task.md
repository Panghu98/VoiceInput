---
change_id: recorder-input-polish
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 已完成
updated_at: 2026-08-12
---

# 录音浮层与直接输入实现任务

## 共享工作

- [x] `SHARED-001` 固化产品、交互、技术和测试契约
  - 需求：REQ-001、REQ-002、REQ-003、REQ-004
  - 依赖：用户 2026-08-11 明确要求
  - 设计：`prd.md`、`interaction.md`、`tech.md`、`test.md`
  - 文件：创建本变更五份台账文档
  - 测试：UT-001、UT-002、UI-001、UI-002、UI-003、UI-004
  - 验证：无占位符、需求均有验收与测试映射、外部依赖均已列出

## 后端实现

- [x] `BE-001` 新增波形灵敏度数据与持久化
  - 需求：REQ-001
  - 依赖：SHARED-001
  - 设计：`tech.md` 4.1、4.2、5
  - 文件：修改 `ProductPreferences.swift`、`Waveform.swift`、`AudioRecorder.swift`、`ApplicationModel.swift`
  - 测试：UT-001
  - 验证：默认低档、三档顺序、持久化、PCM 路径不变

- [x] `BE-002` 移除自动输入剪贴板路径并静默完成
  - 需求：REQ-003、REQ-004
  - 依赖：SHARED-001
  - 设计：`tech.md` 4.3、4.4
  - 文件：修改 `CompletionTextInputTargetPolicy.swift`、`CrossApplicationTextInsertion.swift`、`CrossApplicationTextInputClient.swift`、`ApplicationModel.swift`
  - 测试：UT-002、UI-003、UI-004
  - 验证：自动完成链路无 `NSPasteboard`，成功立即空闲，失败历史保留

## 前端实现

- [x] `FE-001` 增加灵敏度设置并实现长转写末尾跟随
  - 需求：REQ-001、REQ-002、REQ-003
  - 依赖：BE-001、BE-002
  - 设计：`interaction.md` 3 至 6
  - 文件：修改 `SettingsView.swift`、`RecorderPanel.swift`
  - 测试：UI-001、UI-002、UI-003
  - 验证：三档设置可访问、长文本末尾可见、成功态不呈现

## 测试实现

- [x] `TEST-001` 添加并运行预期失败单元测试
  - 需求：REQ-001、REQ-004
  - 依赖：SHARED-001
  - 文件：修改 `VoiceInputCoreTests/main.swift`
  - 测试：UT-001、UT-002
  - 验证：实现前仅因缺少新档位和新目标策略失败

- [x] `TEST-002` 运行实现后核心回归
  - 需求：REQ-001、REQ-004
  - 依赖：BE-001、BE-002、FE-001
  - 文件：更新 `test-report.md`
  - 测试：UT-001、UT-002 与全部既有核心用例
  - 验证：全部通过，退出 `0`

- [x] `TEST-003` 执行正式安装包 UI 与系统集成验收
  - 需求：REQ-001、REQ-002、REQ-003、REQ-004
  - 依赖：INT-001
  - 文件：新增 QA 截图并更新 `test-report.md`
  - 测试：UI-001、UI-002、UI-003、UI-004
  - 验证：Computer Use 操作、截图内联、剪贴板 SHA、日志脱敏与清理均有新鲜证据

## 集成

- [x] `INT-001` 升级版本并完成 Release、ZIP、安装和一致性门禁
  - 需求：REQ-001、REQ-002、REQ-003、REQ-004
  - 依赖：TEST-002
  - 设计：`test.md` 6
  - 文件：修改 `Info.plist`、`verify-release-app.sh`；生成新版本 App 与 ZIP；安装到 `/Applications`
  - 测试：发布脚本、ZIP 完整性、三份主二进制 SHA-256
  - 验证：设置页、Bundle、脚本期望、ZIP 文件名和安装包版本完全一致

## 完成结果

- 版本：`0.1.10 (11)`。
- 核心回归：`138 passed, 0 failed`。
- 正式安装包、ZIP 与 `/Applications` 主二进制 SHA-256 一致。
- UI-001、UI-002、UI-003 通过；UI-004 的无目标决策、剪贴板保持和历史保留通过，瞬时错误浮层未取得单独截图，证据限制已记录在 `test-report.md`。
