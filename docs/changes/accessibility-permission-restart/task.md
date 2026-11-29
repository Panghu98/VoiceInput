---
change_id: accessibility-permission-restart
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
  - REQ-005
status: 完成
updated_at: 2026-08-16
---

# 辅助功能授权完成后的重启提示实施任务

## 共享工作

- [x] `SHARED-001` 建立辅助功能授权转换与重启状态契约
  - 需求：REQ-001、REQ-003、REQ-004
  - 依赖：无
  - 设计：`prd.md` 第 6、7 节；`interaction.md` 第 4、6 节
  - 文件：创建或修改 `mac-app/Sources/VoiceInputCore` 中最小状态模型
  - 测试：UT-060、UT-061、UT-064
  - 验证：已授权启动不提示；未授权到已授权只提示一次；稍后保留状态；撤销后可重新触发；普通组合不受阻

- [x] `SHARED-002` 提供同一 Bundle 的安全重启边界
  - 需求：REQ-002、REQ-003
  - 依赖：SHARED-001
  - 设计：`interaction.md` 第 4.2、5 节
  - 文件：修改 `mac-app/Sources/VoiceInput/SystemClients.swift`、`ApplicationModel.swift`
  - 测试：UT-062、UT-063、UI-062
  - 验证：独立助手成功发起后才退出；助手等待旧 PID 结束再通过 Launch Services 打开当前 Bundle；防重复；失败时保留当前实例并可重试

## 前端实施

- [x] `FE-001` 实现主窗口级授权完成重启确认框
  - 需求：REQ-001、REQ-002
  - 依赖：SHARED-001、SHARED-002
  - 设计：`interaction.md` 第 3、4、7、9 节
  - 文件：修改 `mac-app/Sources/VoiceInput/VoiceInputApp.swift` 或现有主窗口根视图
  - 测试：UI-060、UI-062
  - 验证：准确文案；立即重启与稍后；Return / Escape；同次转换不重复弹出；重启发起中防重复

- [x] `FE-002` 扩展系统权限行与单独 Fn 恢复入口
  - 需求：REQ-003、REQ-004
  - 依赖：SHARED-001、SHARED-002
  - 设计：`interaction.md` 第 5 至 9 节
  - 文件：修改 `mac-app/Sources/VoiceInput/SettingsView.swift`
  - 测试：UI-061、UI-063
  - 验证：未授权、正常已授权、等待重启、正在重启、重启失败状态；普通组合不显示 Fn 提醒；窄窗口与无障碍标签正确

## 测试实施

- [x] `TEST-001` 增加权限转换、稍后、重启顺序与失败单元测试
  - 需求：REQ-001、REQ-002、REQ-003、REQ-004
  - 依赖：SHARED-001、SHARED-002
  - 设计：`test.md` 第 4 节
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 测试：UT-060 至 UT-064
  - 验证：新增行为测试先按预期失败，实现后全部通过

- [x] `TEST-002` 验证版本展示与 Release 发布门禁
  - 需求：REQ-005
  - 依赖：FE-001、FE-002
  - 设计：`test.md` UT-065、UI-064
  - 文件：修改 `mac-app/Resources/Info.plist`、`mac-app/scripts/verify-release-app.sh`，创建 `test-report.md` 与证据
  - 测试：UT-065、UI-064
  - 验证：核心测试、Release 构建、发布脚本、ZIP 完整性、版本与三份主二进制 SHA-256 一致

## 集成

- [x] `INT-001` 执行真实 TCC 授权、稍后与同一 Bundle 重启验收
  - 需求：REQ-001、REQ-002、REQ-003、REQ-004
  - 依赖：FE-001、FE-002、TEST-001、TEST-002
  - 设计：`test.md` UI-060 至 UI-062
  - 文件：创建 `docs/changes/accessibility-permission-restart/evidence/*.jpeg`，更新 `test-report.md`
  - 测试：UI-060、UI-061、UI-062
  - 验证：正式安装包真实未授权到已授权；确认框；稍后入口；旧 PID 退出、新 PID 启动且完整路径一致；截图在报告内直接渲染

- [x] `INT-002` 执行重启后物理 Fn 人工门禁
  - 需求：REQ-004
  - 依赖：INT-001
  - 设计：`test.md` UI-063
  - 文件：更新 `test-report.md`，可用时创建 `evidence/UI-063-physical-fn-after-restart.png`
  - 测试：UI-063
  - 验证：用户在其他应用前台手按物理 Fn，正式安装包出现录音浮层或明确门禁；取消后无音频、正文、历史和统计副作用

## 整合发布复验

- 最终整合分支：`codex/integrate-doubao-accessibility`。
- 正式版本：`0.1.20 (21)`；核心测试 `249 通过，0 失败`。
- `/Applications/VoiceInput.app` 系统页显示辅助功能“可监听 Fn 并写入其他应用”，没有待重启状态；版本显示 `0.1.20 (21)`。
- 最终 ZIP、稳定签名、发布验证和三方主程序 SHA-256 一致性通过。
