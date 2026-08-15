---
change_id: doubao-seed-2-mini-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 完成
updated_at: 2026-08-16
---

# 豆包 Seed 2.0 Mini 测试设计

## 1. 外部依赖清单

| 依赖 | 用途 | 环境/端点 | 账号与权限 | 变量 | 敏感 | 清理 |
| --- | --- | --- | --- | --- | --- | --- |
| 火山方舟 | 真实改写与延迟统计 | `https://ark.cn-beijing.volces.com/api/v3/chat/completions` | 已确认北京区域方舟 API Key，并开通豆包 Seed 2.0 Mini | 由 `--config` 指向的本地 `0600` 配置文件 | 是，不写入仓库或报告 | 无服务端持久数据；仅产生少量推理费用 |

固定测试正文和保护词沿用忽略的 `.env.integration.local` 中 `VOICEINPUT_INTEGRATION_TEXT`、`VOICEINPUT_INTEGRATION_PROTECTED_TOKENS`。不得把密钥、转写正文或响应正文写入已跟踪文件、日志或截图。

## 2. 测试用例

| ID | 类型 | 需求 | 输入 | 预期 |
| --- | --- | --- | --- | --- |
| UT-053 | 单元 | REQ-001 | 读取模型元数据与默认配置 | 豆包模型名、提供方、ID、默认地址一致；旧千问仍可选 |
| UT-054 | 单元 | REQ-002 | 分别构建豆包、千问正式请求 | 豆包仅含 `thinking.type=disabled`；千问仅含 `enable_thinking=false` |
| UT-055 | 单元 | REQ-002 | 分别构建豆包、千问验证请求 | 协议差异与正式请求一致，路径和鉴权正确 |
| UT-056 | 单元 | REQ-003 | 从已保存模型切换并切回 | 未保存模型使用默认地址且密钥为空；切回恢复已保存值 |
| API-008 | 真实集成 | REQ-002 | 豆包短中文改写 | HTTP 2xx、Chat 响应可解析、四字段完整、语义保护通过 |
| PERF-001 | 真实集成 | REQ-003 | 相同短文本顺序请求 30 次 | 记录单次和总耗时；目标 `p50 <= 800ms`、`p95 <= 1200ms` |
| BUILD-001 | 构建 | REQ-001 至 REQ-003 | Release 产品编译 | 退出 0，不执行打包和安装 |
| UI-066 | Computer Use | REQ-001 至 REQ-003 | 正式安装包模型页 | 豆包模型已保存、密钥遮罩、连接可用；版本和安装包一致 |

## 3. 执行约束

- 先执行现有核心基线，再添加预期失败测试，再实现代码并重跑完整核心测试。
- API-008 与 PERF-001 必须走真实火山方舟端点；无已确认密钥时标记阻塞，不用 Mock 替代。
- PERF-001 的 30 个顺序样本复用一个与正式应用一致的持久网络会话。
- 用户追加要求发布后，执行 Computer Use、版本化 ZIP、正式安装和三方主二进制一致性验收。
