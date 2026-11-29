---
change_id: doubao-seed-2-mini-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 完成
updated_at: 2026-08-16
---

# 豆包 Seed 2.0 Mini 任务账本

## 共享工作

- [x] `SHARED-001` 增加豆包模型元数据、默认配置与安全切换策略
  - 需求：REQ-001、REQ-003
  - 测试：UT-053、UT-056
  - 修改：`ModelConfiguration.swift`、`LocalModelConfiguration.swift`

## 后端实现

- [x] `BE-001` 增加提供方感知的正式改写与连接验证请求
  - 需求：REQ-002、REQ-003
  - 依赖：SHARED-001
  - 测试：UT-054、UT-055、API-008、PERF-001
  - 修改：`SpeechPipeline.swift`、`ModelValidationRequestBuilder.swift` 及调用方

## 前端实现

- [x] `FE-001` 把设置选择器接入安全模型切换
  - 需求：REQ-001、REQ-003
  - 依赖：SHARED-001
  - 测试：UT-056、BUILD-001
  - 修改：`ApplicationModel.swift`、`SettingsView.swift`

## 测试与集成

- [x] `TEST-001` 添加预期失败测试并完成核心回归
- [x] `TEST-002` 使用真实火山方舟执行 API 与性能测试
  - 结果：API-008、三类排版和 PERF-001 全部通过；最终 `p50=689ms`、`p95=1034ms`
- [x] `INT-001` 递增版本、构建、打包、安装与发布验收
  - 结果：`0.1.20 (21)`、稳定签名、ZIP、正式安装和三方主程序 SHA-256 一致
- [x] `UI-001` Computer Use 真实安装包验收
  - 结果：ASR 与改写均为已保存且连接可用；系统页版本与辅助功能状态正确

## 基线

- Worktree：`/Users/panghu/.codex/worktrees/voice-input-doubao-integration`
- 分支：`codex/integrate-doubao-accessibility`
- 基线提交：`f9c689c`
- 核心测试：`189 通过，0 失败`。

## 当前状态

- 预期失败：新增测试先因缺少豆包模型、切换策略和强类型请求入口而编译失败，退出 `1`。
- 最终整合核心回归：`249 通过，0 失败`，退出 `0`。
- 全量 Release 编译：应用、核心测试与真实改写测试工具全部编译通过，退出 `0`。
- 真实 API-008 为 HTTP 200，四字段、关闭思考、保护词和顺序通过；三类排版通过。
- 30 次性能最终为 `p50=689ms`、`p95=1034ms`；性能入口复用与正式应用一致的持久网络会话。
- 正式 `0.1.20 (21)` 已签名、打包、安装并完成 UI 与哈希一致性验收。
