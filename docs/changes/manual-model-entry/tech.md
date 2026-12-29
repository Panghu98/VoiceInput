# 技术设计

将 RewriteModel 与 ASRModel 从封闭枚举改为值类型，保留已知静态项与现有公共访问方式。RewriteModel 接受自定义 code，旧 JSON 的字符串形态保持不变。ASRModel 携带明确的 protocolKind；ASR 配置在自定义项中额外保存 protocol 字段，旧已知 code 可推断原协议；未知 code 缺协议时拒绝导入，避免静默路由。

复用原有 ASR 两个报文适配器，不修改音频采样、帧序列或权限。允许自定义 WebSocket 路径，保留旧千问 inference → realtime 迁移。校验和正式请求均传递所选协议。LLM 普通自定义模型仅发送 model/messages/stream，避免强制厂商扩展参数；内置模型连接原厂主机时继续沿用已验证的关闭思考和 JSON 参数，连接其他网关时也使用通用字段。继续用原解析器、超时、错误回退及用量回调。

共享 URL 处理：HTTPS/WSS，回环本机允许 HTTP/WS，拒绝凭证内嵌与片段；LLM 末尾 /chat/completions 不重复追加。存储保持 version 1、原子写入和 0600 权限。

涉及 ModelConfiguration、LocalModelConfiguration、ModelEndpointConfiguration、ModelValidationRequestBuilder、SpeechPipeline、ProcessingFeedback、ModelConnectionValidator、ApplicationModel、SettingsView、导入预览，以及对应测试。

OpenAI 官方协议参考：https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create 。已打开核对 model/messages 和 Bearer 鉴权；新实现不要求 Responses。

ASRModel 的相等比较及哈希必须同时包含 rawValue 和 protocolKind，不能沿用只比较 rawValue 的默认 RawRepresentable 实现。否则切换协议无法进入未保存状态，预设识别也会丢失显式协议。UT-MANUAL-19~21 和原生 UI-PROTOCOL 覆盖此约束。
