# 两种实时 ASR 协议的接入差异

核对日期：2026-11-05。这里比较声流当前的豆包流式 ASR 与 Qwen-ASR-Realtime，不比较语音聊天或 TTS，也不作识别准确率排名。

两者都使用 WebSocket，但其上的 ASR 消息协议不同。因此可以共用产品界面及“开始、发送音频、结束、返回文字”的应用接口，向服务商发送时仍要按各自格式转换。

| 项目 | 豆包实时 ASR | Qwen-ASR-Realtime |
| --- | --- | --- |
| 消息格式 | 专用二进制消息头和负载；消息头区分配置、音频、结果及压缩 | JSON 事件；音频放在 input_audio_buffer.append 的 Base64 字段中 |
| 模型标识 | X-Api-Resource-Id 资源 ID，新控制台使用 X-Api-Key 鉴权 | URL 的 model 查询参数指定模型 |
| 结束识别 | 最后音频包使用结束标志，可携带负序号 | session.finish 后等待 session.finished 与最终文字 |

以上字段来自 [火山引擎官方 ASR API](https://www.volcengine.com/docs/6561/1354869)、[千问客户端事件](https://help.aliyun.com/en/model-studio/qwen-asr-realtime-client-events)、[千问 WebSocket 接入概览](https://help.aliyun.com/en/model-studio/realtime-websocket-overview)。

声流当前共用 RealtimeASRClient 的 start / append / finish 和转写回调，内部按 ASRProtocolKind 使用两个已有消息适配分支；API Key、code、Base URL 则使用同一套表单。任意第三方 URL 不能可靠表明其报文格式，需明确兼容哪种协议；完全不同的协议需要新增适配，不应尝试只改 URL 就发送现有报文。

字段外置没有改造音频或服务端协议。随后 0.1.75 修正了模型 code 与协议的相等比较，并使用当前已授权配置完成各一次真实 ASR / LLM 联调，结果见 test-report.md。
