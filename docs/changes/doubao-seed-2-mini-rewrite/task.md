---
change_id: doubao-seed-2-mini-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 编码完成，待打包
updated_at: 2026-08-15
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
- [ ] `TEST-002` 使用真实火山方舟执行 API 与性能测试
  - 状态：阻塞；本机当前保存模型为 `qwen-flash`，新 Worktree 缺少忽略的固定测试夹具，未发起网络请求
- [ ] `INT-001` 递增版本、构建、打包、安装与发布验收
  - 状态：按用户要求等待确认，不在本轮执行
- [ ] `UI-001` Computer Use 真实安装包验收
  - 状态：按用户要求不执行

## 基线

- Worktree：`/Users/panghu/.codex/worktrees/voice-input-doubao-rewrite`
- 分支：`codex/feat-doubao-seed-2-mini-rewrite`
- 基线提交：`f9c689c`
- 核心测试：`189 通过，0 失败`。

## 当前状态

- 预期失败：新增测试先因缺少豆包模型、切换策略和强类型请求入口而编译失败，退出 `1`。
- 编码后核心回归：`202 通过，0 失败`，退出 `0`。
- 全量 Release 编译：应用、核心测试与真实改写测试工具全部编译通过，退出 `0`。
- 已实现 `--iterations 30` 真实性能入口，验收目标为 `p50 <= 800ms`、`p95 <= 1200ms`；待豆包配置确认后执行。
- 未执行：真实模型调用、Computer Use、版本递增、App 打包、安装与发布验证。
