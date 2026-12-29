---
change_id: primary-navigation-home-model-config
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
  - REQ-005
status: 已完成
updated_at: 2026-08-13
---

# 一级导航、主页结果与模型配置任务账本

## 共享工作

- [x] `SHARED-001` 固化一级设置分类与完成后页面保持策略
  - 需求：REQ-001、REQ-003
  - 依赖：无
  - 设计：`prd.md` REQ-001 / REQ-003；`interaction.md` 第 3、4 节
  - 修改：`mac-app/Sources/VoiceInputCore/SettingsPage.swift`；按需新增完成导航策略文件
  - 测试：UT-049、UT-051
  - 验证：四个设置页面稳定顺序；完成、失败、取消均不强制跳页

- [x] `SHARED-002` 增加模型阶段原子保存能力
  - 需求：REQ-004、REQ-005
  - 依赖：无
  - 设计：`prd.md` 5.4；`interaction.md` 模型保存时序
  - 修改：`mac-app/Sources/VoiceInputCore/LocalModelConfiguration.swift`
  - 测试：UT-052、API-005
  - 验证：保存单阶段不覆盖另一阶段，文件与目录权限保持 `0600 / 0700`

## 前端实现

- [x] `FE-001` 把设置分类提升为主侧栏一级入口
  - 需求：REQ-001、REQ-005
  - 依赖：SHARED-001
  - 设计：`interaction.md` 第 3、5、9 节
  - 修改：`ContentView.swift`、`ApplicationModel.swift`、`SettingsView.swift`；停止导航到 `ModesView.swift`
  - 测试：UI-054、UI-055
  - 验证：两个不可点击分组、七个一级入口、无第二导航列，系统合并版本和诊断

- [x] `FE-002` 在主页合并模式和最近一次最终结果
  - 需求：REQ-002、REQ-003
  - 依赖：SHARED-001、FE-001
  - 设计：`interaction.md` 第 4 至 9 节
  - 修改：`HomeView.swift`、`ApplicationModel.swift`
  - 测试：UT-050、UT-051、UI-054、UI-056、UI-057
  - 验证：主页模式选择持久化；空态和最终结果完整；完成后保持当前页

- [x] `FE-003` 实现模型阶段级草稿、保存和验证状态
  - 需求：REQ-004
  - 依赖：SHARED-002、FE-001
  - 设计：`interaction.md` 模型阶段状态矩阵与组件契约
  - 修改：`ApplicationModel.swift`、`SettingsView.swift`
  - 测试：UT-052、API-005、UI-058
  - 验证：每阶段独立保存；另一阶段无效草稿不阻塞 / 不丢失；ASR 唯一模型只读

## 测试实现

- [x] `TEST-001` 建立新契约的预期失败测试
  - 需求：REQ-001、REQ-002、REQ-003、REQ-004
  - 依赖：无
  - 修改：`mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 测试：UT-049 至 UT-052、API-005
  - 验证：实现前退出 `1`；缺少 `save(asr:)`、`save(rewrite:)` 与 `InputCompletionNavigationPolicy`，符合预期失败原因

- [x] `TEST-002` 执行核心与真实模型回归
  - 需求：REQ-004、REQ-005
  - 依赖：SHARED-001、SHARED-002、FE-002、FE-003
  - 报告：`test-report.md`
  - 测试：全部核心、API-005、API-006、API-007
  - 验证：真实服务、协议、结构、语义保护、耗时和脱敏约束有新鲜证据

- [x] `TEST-003` 用 Computer Use 验证真实安装包并保存内联证据
  - 需求：REQ-001 至 REQ-005
  - 依赖：FE-001 至 FE-003、INT-001
  - 报告：`test-report.md`
  - 测试：UI-054 至 UI-059
  - 验证：一级导航、主页、模型、系统和正式版本截图存在、可渲染、不含敏感信息

## 集成

- [x] `INT-001` 递增版本并构建、压缩、安装同一 Release App
  - 需求：REQ-005
  - 依赖：FE-001 至 FE-003、TEST-001
  - 修改：`mac-app/Resources/Info.plist`、`mac-app/scripts/verify-release-app.sh`
  - 生成：`mac-app/dist/VoiceInput.app`、版本化 ZIP、`/Applications/VoiceInput.app`
  - 测试：UI-059
  - 验证：核心、真实模型、Release、发布脚本、ZIP、安装、界面版本和 SHA-256 一致

## 当前状态

- 变更前基线：`179 通过，0 失败`，耗时 `5.55s`，退出 `0`。
- 最终验证：核心测试 `185 通过，0 失败`；API-006 / API-007 真实服务回归通过；UI-054 至 UI-059 通过。
- 正式交付：`0.1.16 (17)` 已构建、稳定签名、压缩并安装到 `/Applications/VoiceInput.app`，dist 与安装主程序 SHA-256 一致。
- 剩余阻塞：无。
