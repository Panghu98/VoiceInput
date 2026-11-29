---
change_id: doubao-seed-2-mini-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 完成
updated_at: 2026-08-16
---

# 豆包 Seed 2.0 Mini 技术设计

## 1. 分层与改动点

- `VoiceInputCore/ModelConfiguration.swift`：增加豆包模型、提供方、默认地址和改写协议类型。
- `VoiceInputCore/LocalModelConfiguration.swift`：全新配置默认使用豆包；增加无副作用的模型切换策略。
- `VoiceInputCore/SpeechPipeline.swift`：正式请求改为接收强类型 `RewriteModel`，按协议生成关闭思考参数。
- `VoiceInputCore/ModelValidationRequestBuilder.swift`：连接验证复用同一模型协议分支。
- `VoiceInput/ApplicationModel.swift` 与 `SettingsView.swift`：集中处理模型切换，避免直接改枚举造成地址和密钥串用。

## 2. 协议

共同请求：

- 方法与路径：`POST <baseURL>/chat/completions`
- 鉴权：`Authorization: Bearer <API Key>`
- 内容类型：`application/json`
- 正式请求保持 `response_format.type=json_object`、`temperature=0`、`stream=false` 和现有四字段提示词。

提供方差异：

| 协议类型 | 模型 | 关闭思考字段 |
| --- | --- | --- |
| `qwenChatCompletions` | 千问 Plus / Flash | `enable_thinking: false`；保持既有四字段提示词与排版规则 |
| `doubaoChatCompletions` | 豆包 Seed 2.0 Mini | `thinking: {"type":"disabled"}`；明确四字段类型、空数组规则和等价精简排版规则 |

禁止在同一个请求中同时发送两个提供方的思考字段。响应继续解析 `choices[0].message.content` 中的 JSON，不改变语义守卫和回退链路。

## 3. 兼容性与安全

- Codable 枚举增加新 case，不影响旧配置解码。
- `.default` 只在配置文件不存在时生效，因此不会迁移现有用户。
- 跨模型切换不持久化，直到用户明确点击保存。
- 切到不是当前已保存的模型时清空密钥草稿，防止跨提供方泄露或误鉴权。
- 日志只记录模型、主机、路径与耗时，不记录密钥、输入或改写正文。

## 4. 性能与失败处理

- 请求仍为单次、非流式调用，不增加重试或二次校验。
- 性能入口像正式 `RewriteClient` 一样在顺序请求间复用同一个 `URLSession`，不把每个样本重复 TLS 建连的额外抖动算入模型 RT。
- 关闭思考以减少首包和完整响应时间；20 秒仅是网络超时上限，不代表性能验收线。
- HTTP、响应格式或语义保护失败时沿用现有错误和原声回退。
- 约 1 秒目标必须由真实火山方舟请求统计验证；缺少 API Key 时报告阻塞。
