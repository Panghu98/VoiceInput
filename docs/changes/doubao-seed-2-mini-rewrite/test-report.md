---
change_id: doubao-seed-2-mini-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 完成
updated_at: 2026-08-16
---

# 豆包 Seed 2.0 Mini 测试报告

## 1. 最终结论

豆包 Seed 2.0 Mini 已在真实火山方舟边界通过连接、结构、语义保护、三类排版和 30 次性能验收。最终样本为 `30/30` 个 HTTP 200，`p50=689ms`、`p95=1034ms`，满足 `p50 <= 800ms`、`p95 <= 1200ms`。最终整合核心回归为 `249 通过，0 失败`。

正式版本为 `0.1.20 (21)`，使用 `VoiceInput Local Code Signing` 稳定签名。版本化 ZIP、ZIP 解包件、`dist` 和 `/Applications` 均通过发布验证，三份主程序 SHA-256 完全一致。Computer Use 在最终安装包确认豆包 ASR 与改写模型均已保存并显示“连接可用”，密钥全程遮罩。

## 2. 运行环境

| 项目 | 实际值 |
| --- | --- |
| 日期 / 时区 | 2026-08-16 / Asia/Shanghai |
| Worktree | `/Users/panghu/.codex/worktrees/voice-input-doubao-integration` |
| 分支 / 基线 | `codex/integrate-doubao-accessibility` / `origin/main@f9c689c` |
| Swift 配置 | SwiftPM Release，macOS arm64 |
| 正式安装 | `/Applications/VoiceInput.app`，`0.1.20 (21)` |
| 火山方舟端点 | `https://ark.cn-beijing.volces.com/api/v3/chat/completions` |
| 模型 | `doubao-seed-2-0-mini-260428` |

## 3. 外部依赖与敏感数据

| 依赖 | 配置状态 | 接受信号 | 清理 / 约束 |
| --- | --- | --- | --- |
| 火山方舟 | 北京区域 API Key 已配置；目标模型已开通；本地配置权限 `0600` | HTTP 200、四字段、无 reasoning、保护词和顺序通过 | 无服务端持久数据；产生少量推理费用；不输出 Key、正文或响应正文 |
| 固定测试夹具 | 使用忽略文件 `.env.integration.local` 中的非敏感固定变量 | 只输出字符数、保护词数量与耗时 | 不把固定正文写入报告或日志 |
| Computer Use | 最终正式安装包 | 模型已保存且两条连接均可用 | 截图中安全文本栏保持遮罩 |

## 4. 用例结果

| 用例 | 输入与预期 | 实际输出 | 耗时 / 退出 | 状态 |
| --- | --- | --- | --- | --- |
| UT-053 至 UT-056 | 模型元数据、安全切换、供应商协议和强类型豆包提示 | 最终整合核心 `249 通过，0 失败` | `0.46s` 增量 / `0` | 通过 |
| API-008 | 16 字固定短文本、5 个保护词；HTTP 2xx、四字段、无思考 | HTTP 200；四字段与生产解析通过；`reasoning_tokens=0`；保护词 `5/5` | `802ms` / `0` | 通过 |
| API-004 补充回归 | 有序、无序、单段三类固定输入 | 三类均 HTTP 200；结构、总领句、保护词和顺序通过 | `863ms`、`1170ms`、`746ms`；总计 `2781ms` / `0` | 通过 |
| PERF-001 | 同一短文本顺序请求 30 次，复用正式应用同类持久会话 | `30/30` HTTP 200；`p50=689ms`、`p95=1034ms`、总计 `22835ms` | `22.835s` / `0` | 通过 |
| BUILD-001 | Release 产品、稳定签名与发布验证 | VoiceInput `3296 KB`；版本、图标、签名、指定要求和 Info.plist 均通过 | 退出 `0` | 通过 |
| UI-066 | 最终安装包模型页 | 豆包 ASR 与改写均“已保存”“连接可用”；改写 ID 与北京 Base URL 正确 | Computer Use / `0` | 通过 |

![UI-066 - 正式安装包双模型连接](evidence/ui-model-connections-0.1.20.png)

## 5. Release、ZIP 与安装一致性

| 检查 | 实际结果 |
| --- | --- |
| 版本 | `0.1.20 (21)` |
| ZIP | `mac-app/dist/VoiceInput-0.1.20-arm64-20260816.zip`，`816098` bytes |
| ZIP SHA-256 | `5231909db9c4952c2ab0477f6706acd4d5d111f53f6f260b812e40425de52156` |
| 主程序 SHA-256 | `1a9c14e66bf25edb6424e3f5aba0251a5f535b645c5a300ad8a9cafa39b30d0f` |
| 三方一致性 | `dist`、ZIP 解包件、`/Applications` 完全一致 |
| 签名 | `VoiceInput Local Code Signing`；非 ad-hoc；指定要求不依赖 CDHash |

## 6. 异常、修复与约束检查

- 首次使用了非方舟推理密钥，真实连接返回 HTTP 401；用户改用北京方舟 API Key 后鉴权通过。
- 目标模型尚未开通时返回 HTTP 404；开通后真实请求进入模型。
- 首次真实改写虽为 HTTP 200，但 `grammar_issues` 返回字符串而不是字符串数组。测试只输出字段类型、不输出正文；随后把强类型与空数组规则限定在豆包提示词，千问既有提示保持不变。
- 初版性能测试每个样本新建 `URLSession`，`p50=791ms`、`p95=1497ms`，混入重复 TLS 建连。修正为与正式 `RewriteClient` 相同的持久会话后通过；一次后续样本为 `p95=1240ms`，因此继续压缩豆包专用等价排版规则，而不是放宽阈值。
- 首版精简规则的无序输入被压成单段；补回“无序并列必须逐行使用 `- `”后，有序、无序和单段三类全部通过。最终性能为 `p50=689ms`、`p95=1034ms`。
- 请求始终保持单次、非流式、`temperature=0`、`response_format.type=json_object` 和 `thinking.type=disabled`；未增加重试或第二次模型调用。

## 7. 清理与未覆盖项

- 未把 API Key、Authorization、固定正文、响应正文或用户输入写入仓库、报告、日志或截图。
- 火山方舟请求无持久远端数据；正式配置保持 `0600`。
- 旧同版本预优化 ZIP 仅保留在忽略的 `mac-app/dist` 作为本地回滚资料，不进入提交。
- 本变更没有剩余失败、阻塞或未覆盖必需用例。
