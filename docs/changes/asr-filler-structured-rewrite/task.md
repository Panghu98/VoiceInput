---
change_id: asr-filler-structured-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 实现中
updated_at: 2026-08-12
---

# 开头口头词过滤与自适应排版实现任务

## 共享工作

- [x] `SHARED-001` 固化产品、技术与测试契约
  - 需求：REQ-001、REQ-002、REQ-003
  - 依赖：用户批准“执行”
  - 设计：`prd.md`、`tech.md`、`test.md`
  - 文件：创建本变更设计与任务台账
  - 测试：UT-042、UT-043、UT-044、API-004、UI-005、UI-006
  - 验证：无占位符；需求、边界、外部依赖和清理均已明确

- [x] `SHARED-002` 补齐总领句保留产品、技术与测试契约
  - 需求：REQ-002、REQ-003
  - 依赖：用户反馈并要求修复
  - 设计：`prd.md`、`tech.md`、`test.md`
  - 文件：更新既有变更设计与任务台账
  - 测试：UT-043、UT-045、API-004、UI-006
  - 验证：明确“禁止新增引言”不得解释为删除原文总领句

## 后端实现

- [x] `BE-001` 实现开头口头词清理与双文本结果链路
  - 需求：REQ-001、REQ-003
  - 依赖：SHARED-001、TEST-001
  - 设计：`tech.md` 3、4.1、4.2、4.4、5
  - 文件：修改 `SpeechPipeline.swift`、`SpeechPipelineClients.swift`、`ApplicationModel.swift`
  - 测试：UT-042、UT-044
  - 验证：实时正文与降级正文被清理，历史原声保留，边界词不误删

- [x] `BE-002` 增强轻量改写的内容感知排版契约
  - 需求：REQ-002、REQ-003
  - 依赖：SHARED-001、TEST-001
  - 设计：`tech.md` 4.3
  - 文件：修改 `SpeechPipeline.swift`
  - 测试：UT-043、API-004
  - 验证：有序、无序、分段、单段与禁止扩写规则进入生产请求，四字段协议不变

- [x] `BE-003` 实现总领句提示与确定性语义保护
  - 需求：REQ-002、REQ-003
  - 依赖：SHARED-002、TEST-005
  - 设计：`tech.md` 4.3、4.4
  - 文件：修改 `mac-app/Sources/VoiceInputCore/SpeechPipeline.swift`、`mac-app/Sources/VoiceInput/SpeechPipelineClients.swift`
  - 测试：UT-043、UT-045
  - 验证：遗漏或自拟标题均恢复原文总领句，已保留时不重复，普通正文不改变

## 测试实现

- [x] `TEST-001` 添加并运行预期失败核心用例
  - 需求：REQ-001、REQ-002、REQ-003
  - 依赖：SHARED-001
  - 设计：`test.md` 4
  - 文件：修改 `mac-app/Tests/VoiceInputCoreTests/main.swift`
  - 测试：UT-042、UT-043、UT-044
  - 验证：实现前只因缺少清理器、双文本结果和排版规则失败

- [x] `TEST-002` 扩展并执行真实 qwen-flash 排版集成
  - 需求：REQ-002、REQ-003
  - 依赖：BE-002
  - 设计：`test.md` 3、5
  - 文件：修改 `VoiceInputRewriteIntegrationTests/main.swift`、`.env.integration.example`、忽略的 `.env.integration.local`；创建/更新 `test-report.md`
  - 测试：API-004
  - 验证：三类输入的结构、项目数、顺序、保护词、四字段、无 reasoning、耗时和退出状态均有脱敏证据

- [x] `TEST-003` 运行最终核心回归
  - 需求：REQ-001、REQ-002、REQ-003
  - 依赖：BE-001、BE-002
  - 设计：`test.md` 7
  - 文件：更新 `test-report.md`
  - 测试：UT-042、UT-043、UT-044 与全部既有用例
  - 验证：全部通过，退出 `0`

- [x] `TEST-004` 执行正式安装包真实录音与跨应用 UI 验收
  - 需求：REQ-001、REQ-002、REQ-003
  - 依赖：INT-001、TEST-002
  - 设计：`test.md` 6、8
  - 文件：生成 QA 截图并更新 `test-report.md`
  - 测试：UI-005、UI-006
  - 验证：Computer Use、真实麦克风/ASR/改写、TextEdit、剪贴板和内联截图均有新鲜证据；不可用则准确记录阻塞

- [x] `TEST-005` 添加预期失败用例并执行核心与真实模型回归
  - 需求：REQ-002、REQ-003
  - 依赖：SHARED-002
  - 设计：`test.md` 4、5
  - 文件：修改核心测试、真实模型测试和忽略的集成夹具；更新 `test-report.md`
  - 测试：UT-043、UT-045、API-004
  - 验证：旧实现因缺少总领句保护失败；新实现全量核心与真实 qwen-flash 通过

- [ ] `TEST-006` 正式安装包总领句与版本 UI 验收
  - 需求：REQ-002、REQ-003
  - 依赖：BE-003、INT-002
  - 设计：`test.md` 6、7、8
  - 文件：生成新鲜 QA 截图并更新 `test-report.md`
  - 测试：UI-006、INT-002
  - 验证：总领句在列表前可见；设置页显示新版本；截图内联且无敏感信息

## 集成

- [x] `INT-001` 升级版本并完成 Release、ZIP、安装和一致性门禁
  - 需求：REQ-001、REQ-002、REQ-003
  - 依赖：TEST-003
  - 设计：`test.md` 7
  - 文件：修改 `Info.plist`、`verify-release-app.sh`；生成 `VoiceInput.app`、版本化 ZIP并安装到 `/Applications`
  - 测试：发布脚本、ZIP 完整性、设置页版本、三份主二进制 SHA-256
  - 验证：版本统一为 `0.1.11 (12)`，全部门禁退出 `0`

- [ ] `INT-002` 升级到 `0.1.12 (13)` 并完成发布门禁
  - 需求：REQ-002、REQ-003
  - 依赖：BE-003、TEST-005
  - 设计：`test.md` 7
  - 文件：修改 `Info.plist`、`verify-release-app.sh`；生成新版 app、ZIP 并安装
  - 测试：Release、发布脚本、ZIP 完整性、设置页版本、三份主二进制 SHA-256
  - 验证：版本统一为 `0.1.12 (13)`，全部门禁退出 `0`

## 完成结果

- 核心回归：`148 通过，0 失败`。
- 真实模型：qwen-flash 有序、无序、单段三类排版全部通过，均为 HTTP `200`。
- 真实系统边界：Qwen3 Realtime ASR 开头口头词清理、TextEdit 多行直接输入、无成功提示、剪贴板保持均通过。
- 发布交付：`VoiceInput 0.1.11 (12)` 已构建、验证、压缩并安装；dist、ZIP 与 `/Applications` 主二进制 SHA-256 一致。总领句回归修复完成后将在此追加 `0.1.12 (13)` 结果。
