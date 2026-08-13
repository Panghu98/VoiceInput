# 使用 websocat 验证阿里云百炼实时 ASR WebSocket

## 1. 结论与当前状态

验证脚本位于 `scripts/verify-dashscope-asr-websocket.sh`，支持两级验收：

1. `handshake`：验证 DNS、TLS、WebSocket Upgrade 和 API Key 鉴权。
2. `full`：在握手基础上完整执行 `run-task → task-started → 二进制音频 → result-generated → finish-task → task-finished`。

当前已知 Workspace ID 为 `llm-x451952m5va1bu7o`。地域、API Key、准确模型 ID 和测试音频尚未提供，脚本中已保留占位符，因此当前不能得出“真实连接已通过”的结论。补齐参数并获得 `PASS` 输出后，才能判定对应级别的连接正常。

2026-08-05 已用 `websocat 1.14.1` 和无效占位 Key 对两个地域地址进行受控握手，二者均到达阿里云服务端并返回 `401 Unauthorized`。这证明当前机器到两个域名的 DNS、TLS 和 HTTP/WebSocket 握手入口可达，也证明鉴权确实发生在握手阶段；由于没有真实 Key，该结果不是鉴权成功，也不能识别 Workspace 实际所属地域。

## 2. 待补参数

| 环境变量 | 当前值/占位符 | 必选模式 | 说明 |
| --- | --- | --- | --- |
| `WORKSPACE_ID` | `llm-x451952m5va1bu7o` | 全部 | 已补齐，可用环境变量覆盖 |
| `DASHSCOPE_REGION` | `<cn-beijing-or-ap-southeast-1>` | 全部 | 华北 2 用 `cn-beijing`，新加坡用 `ap-southeast-1` |
| `DASHSCOPE_API_KEY` | `<your-dashscope-api-key>` | 全部 | 必须与所选地域及 Workspace 匹配 |
| `ASR_MODEL` | `<your-asr-model-id>` | `full` | 填控制台实际开通的模型 ID，例如 `fun-asr-realtime`；不要只填产品展示名 |
| `AUDIO_FILE` | `<absolute-path-to-mono-audio-file>` | `full` | 单声道短音频的绝对路径 |
| `AUDIO_FORMAT` | `<pcm-or-wav-or-mp3>` | `full` | 支持 `pcm/wav/mp3/opus/speex/aac/amr` |
| `SAMPLE_RATE` | `<sample-rate-hz>` | `full` | 与音频真实采样率一致，至少 `16000` |

用户提供的 `Qwen-Audio-3.0-ASR-Flash-Streaming` 是产品名称，但当前信息里没有可直接用于 `payload.model` 的精确模型 ID，脚本不会自行猜测。请以百炼控制台实际开通项或对应模型文档为准；Fun-ASR 可先用当前官方示例 ID `fun-asr-realtime`。

不要把真实 API Key 写进脚本或提交到版本控制；只在当前终端通过环境变量传入。受 `websocat` Header 参数机制限制，运行期间 API Key 会短暂出现在本机进程参数中，因此这个脚本只应用于受信任机器上的临时诊断，不作为生产客户端。

## 3. 服务地址和请求头

华北 2（北京）：

```text
wss://llm-x451952m5va1bu7o.cn-beijing.maas.aliyuncs.com/api-ws/v1/inference
```

新加坡：

```text
wss://llm-x451952m5va1bu7o.ap-southeast-1.maas.aliyuncs.com/api-ws/v1/inference
```

握手至少携带：

```text
Authorization: Bearer <your-dashscope-api-key>
User-Agent: VoiceInput-websocat-validation/1.0
```

`X-DashScope-WorkSpace` 是可选请求头。这里已使用 Workspace 专属域名，因此脚本默认不重复发送该头。`X-DashScope-DataInspection` 也按官方建议默认不发送。

脚本每次调用 `websocat` 前都会打印参数完全展开后的最终命令。为避免终端录屏、日志或聊天记录泄露凭证，打印内容中的 API Key 固定显示为 `<redacted>`，但实际进程仍使用环境变量中的原始 Key。

## 4. 验证时序与门禁

```mermaid
sequenceDiagram
    actor U as 验证人员
    participant S as 验证脚本
    participant W as websocat
    participant A as 阿里云百炼 ASR

    U->>S: 通过环境变量补齐参数
    S->>S: 检查占位符、地域、音频格式和文件
    alt 参数未补齐或非法
        S-->>U: FAIL，指出具体缺失参数
    else 参数检查通过
        S->>W: WSS URL + Authorization
        W->>A: DNS/TLS/WebSocket Upgrade
        alt 401/403 或网络失败
            A-->>W: 握手失败
            W-->>S: 非 0 退出码与脱敏错误
            S-->>U: FAIL，检查地域、Workspace、API Key、网络
        else 握手成功
            A-->>W: 101 Switching Protocols
            alt handshake 模式
                S-->>U: PASS，鉴权握手可用
                S->>W: 正常关闭
            else full 模式
                S->>W: 文本帧 run-task
                W->>A: run-task
                alt 未收到 task-started 或 task-failed
                    A-->>W: 超时或失败事件
                    S-->>U: FAIL，检查模型 ID 和任务参数
                else 收到 task-started
                    A-->>W: task-started
                    loop 每约 100 ms 一帧
                        S->>W: Base64 输入，转换为二进制帧
                        W->>A: 单声道音频二进制帧
                        A-->>W: result-generated
                        W-->>S: 实时识别结果
                    end
                    S->>W: 文本帧 finish-task
                    W->>A: finish-task
                    alt 收到 task-finished
                        A-->>W: result-generated / task-finished
                        S-->>U: PASS，完整 ASR 链路正常
                    else task-failed 或超时
                        A-->>W: task-failed 或无结束事件
                        S-->>U: FAIL，保留服务端错误供排查
                    end
                end
            end
        end
    end
```

关键验收门禁：

- `handshake` 的 `PASS` 仅证明地址、网络和鉴权可用，不证明模型任务与音频格式正确。
- `full` 必须先收到 `task-started` 才发送音频；最终收到 `task-finished` 才算完整通过。
- `task-failed`、握手非零退出、启动/结束超时均判定失败。
- `result-generated` 用于人工确认确实产生了合理的识别文本。

## 5. 安装和运行

macOS 安装 `websocat`：

```bash
brew install websocat
```

先做鉴权握手验证：

```bash
cd /Users/panghu/work/voice-input

export DASHSCOPE_REGION='<cn-beijing-or-ap-southeast-1>'
export DASHSCOPE_API_KEY='<your-dashscope-api-key>'

VERIFY_MODE=handshake \
  ./scripts/verify-dashscope-asr-websocket.sh
```

再做完整音频链路验证：

```bash
cd /Users/panghu/work/voice-input

export DASHSCOPE_REGION='<cn-beijing-or-ap-southeast-1>'
export DASHSCOPE_API_KEY='<your-dashscope-api-key>'
export ASR_MODEL='<your-asr-model-id>'
export AUDIO_FILE='<absolute-path-to-mono-audio-file>'
export AUDIO_FORMAT='<pcm-or-wav-or-mp3>'
export SAMPLE_RATE='<sample-rate-hz>'

VERIFY_MODE=full \
  ./scripts/verify-dashscope-asr-websocket.sh
```

对于 16 kHz、16-bit、单声道 PCM，脚本默认每帧 `3200` 字节并间隔 `0.1` 秒，等价于约 100 ms 音频。其他格式仍以 3200 字节切片用于调通；如服务端对具体编码的分块有额外要求，可通过 `CHUNK_BYTES` 和 `CHUNK_INTERVAL_SECONDS` 调整。

## 6. 事件报文

脚本发送的 `run-task` 文本帧结构：

```json
{
  "header": {
    "action": "run-task",
    "task_id": "<generated-uuid>",
    "streaming": "duplex"
  },
  "payload": {
    "task_group": "audio",
    "task": "asr",
    "function": "recognition",
    "model": "<your-asr-model-id>",
    "parameters": {
      "format": "<pcm-or-wav-or-mp3>",
      "sample_rate": "<sample-rate-hz>"
    },
    "input": {}
  }
}
```

脚本发送的 `finish-task` 文本帧结构：

```json
{
  "header": {
    "action": "finish-task",
    "task_id": "<same-generated-uuid>",
    "streaming": "duplex"
  },
  "payload": {
    "input": {}
  }
}
```

说明：真实报文中的 `sample_rate` 是整数，文档示例为了保留占位符写成字符串；脚本会校验并输出整数 JSON 值。`task_id` 在一次任务的 `run-task` 与 `finish-task` 中保持一致。

## 7. 失败排查

| 现象 | 判定 | 优先检查 |
| --- | --- | --- |
| 握手返回 401/403 | 鉴权失败 | API Key 是否有效、是否属于所选地域、是否有 Workspace 权限 |
| DNS/TLS/连接超时 | 网络层失败 | 地域域名、代理、证书、公司网络出口 |
| 握手成功但无 `task-started` | 任务参数失败 | 精确模型 ID、模型是否已开通、音频参数 |
| 收到 `task-failed` | 服务端明确拒绝/处理中断 | 直接查看事件中的 `error_code`、`error_message` 和 Request ID |
| 有 `task-started` 但无合理文本 | 音频输入问题 | 单声道、实际编码、采样率、音频非空、切片节奏 |
| 没有 `task-finished` | 结束流程失败 | `finish-task` 的 `task_id` 是否一致、是否过早断开、服务端错误 |

## 8. 参考

- [阿里云百炼 Fun-ASR 实时语音识别 WebSocket API](https://help.aliyun.com/zh/model-studio/fun-asr-realtime-websocket-api)
- [Fun-ASR 客户端事件](https://help.aliyun.com/zh/model-studio/fun-asr-client-events)
- [Fun-ASR 服务端事件](https://help.aliyun.com/zh/model-studio/fun-asr-server-events)
- [实时语音识别用户指南](https://help.aliyun.com/zh/model-studio/real-time-speech-recognition-user-guide)
- [websocat 官方文档](https://github.com/vi/websocat/blob/master/doc.md)
