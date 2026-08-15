---
change_id: doubao-asr-model-picker-names
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 实施中
updated_at: 2026-08-15
---

# 豆包 ASR 配置与模型具体名称实施任务

## 共享工作

- [x] `SHARED-001` 扩展模型元数据与安全切换策略
  - 需求：REQ-001、REQ-003、REQ-004
  - 依赖：无
  - 设计：`tech.md` 第 3、5、6 节；`interaction.md` 第 5 至 7 节
  - 新增/修改：`ASRModelSwitchPolicy.swift`、`ModelConfiguration.swift`、`ApplicationModel.swift`
  - 测试：UT-054、UT-055、UT-060
  - 验证：模型名和 ID 一致；跨供应商清空 Key；旧配置可读

- [x] `SHARED-002` 实现豆包二进制协议核心
  - 需求：REQ-002
  - 依赖：SHARED-001
  - 设计：`tech.md` 第 4 节
  - 新增：`DoubaoRealtimeASRProtocol.swift`
  - 测试：UT-056 至 UT-059
  - 验证：Gzip、帧边界、大端、解析、音频顺序和最后包全部通过

## 后端实现

- [x] `BE-001` 接入供应商请求与真实连接验证
  - 需求：REQ-001、REQ-002、REQ-004
  - 依赖：SHARED-001、SHARED-002
  - 设计：`tech.md` 第 4.1、4.5 节
  - 修改：`ModelValidationRequestBuilder.swift`、`ModelConnectionValidator.swift`
  - 测试：UT-055、API-013、API-014
  - 验证：请求头隔离；豆包初始化响应和千问 session 门禁均工作

- [x] `BE-002` 在生产录音客户端分派千问与豆包协议
  - 需求：REQ-002、REQ-004
  - 依赖：BE-001
  - 设计：`tech.md` 第 4.2 至 4.4、6 节
  - 修改：`SpeechPipelineClients.swift`
  - 测试：UT-057 至 UT-059、API-013、API-014、UI-064
  - 验证：增量、最终、取消、失败、超时和原声→改写顺序符合契约

- [x] `BE-003` 增加可重复豆包真实集成脚本
  - 需求：REQ-002、REQ-004
  - 依赖：SHARED-002、BE-001
  - 设计：`test.md` API-013
  - 新增/修改：`VoiceInputDoubaoASRIntegrationTests/main.swift`、`Package.swift`、`.env.integration.example`
  - 测试：API-013
  - 验证：脚本不打印秘密或正文，保留耗时和清理证据

## 前端实现

- [x] `FE-001` 展示具体模型名称与豆包凭据说明
  - 需求：REQ-001、REQ-003、REQ-004
  - 依赖：SHARED-001
  - 设计：`interaction.md` 第 3、5 至 8 节
  - 修改：`SettingsView.swift`
  - 测试：UI-063
  - 验证：两个 Picker 的选项与选中态均含产品名和 ID；长名称不溢出

## 测试实现

- [x] `TEST-001` 建立预期失败并实现核心测试
  - 需求：REQ-001 至 REQ-004
  - 依赖：无；实现验证依赖 SHARED/BE
  - 设计：`test.md` UT-054 至 UT-060、API-012
  - 修改：`mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 验证入口：`swift run --package-path mac-app -c release VoiceInputCoreTests`

- [ ] `TEST-002` 执行真实模型回归
  - 需求：REQ-001、REQ-002、REQ-004
  - 依赖：BE-001 至 BE-003
  - 设计：`test.md` API-013 至 API-015
  - 报告：`test-report.md`
  - 验证：豆包缺少确认时记阻塞；千问 ASR 与改写必须新鲜回归

- [ ] `TEST-003` 使用 Computer Use 验证正式安装包
  - 需求：REQ-001 至 REQ-004
  - 依赖：FE-001、BE-002、INT-001
  - 设计：`test.md` UI-063 至 UI-065
  - 证据：模型列表、真实录音状态、系统版本截图内联报告
  - 验证：截图无密钥和真实正文；无法执行时准确记阻塞

## 集成

- [x] `INT-001` 递增版本并完成正式构建、ZIP、安装与一致性校验
  - 需求：REQ-004
  - 依赖：SHARED-001、SHARED-002、BE-001 至 BE-003、FE-001、TEST-001
  - 修改：`mac-app/Resources/Info.plist`、`mac-app/scripts/verify-release-app.sh`
  - 测试：UI-065
  - 验证：核心测试、签名策略、Release、发布验证、ZIP、安装、界面版本和 SHA-256

## 当前状态

- 产品、交互、技术和测试契约已固定。
- 当前工作区：独立分支 `codex/feat-doubao-asr-models`，已同步到 `origin/main` 的 `f9c689c`。
- 豆包真实依赖：已从本机生产配置确认小时版模型和非空 Key，并通过仅存于受限临时目录的运行时环境文件执行 API-013；临时文件已自动清理。
- 已完成核心协议、运行时分派、连接验证、模型列表和真实豆包测试入口；核心测试 220/220 通过，完整 App 与集成测试目标可编译。
- API-013 已真实通过：初始化响应 `227ms`、最终结果 `2742ms`、最终文本 `9` 个字符；全程未输出 Key、音频或正文。API-014 千问 ASR 与 API-015 千问 Flash 先前已通过，合并构建仍需新鲜回归。
- UI-063 已通过真实 AX 窗口验证，但截图能力不可用；UI-064 留待合并后的正式安装包执行。
- 用户解锁登录钥匙串后，稳定签名、发布验证、ZIP 解包验证、正式安装及三方 SHA-256 一致性均已通过；当前正式安装版本为 `0.1.18 (19)`。
