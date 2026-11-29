---
change_id: doubao-asr-model-picker-names
status: 完成
updated_at: 2026-08-16
---

# 豆包 ASR 配置与模型具体名称测试报告

## 1. 最终结论

豆包流式语音识别模型 2.0 小时版已合入最终整合版本。最终核心回归 `249 通过，0 失败`；真实 API-013 使用固定非敏感合成语音完成握手、增量与最终转写，初始化 `220ms`、总耗时 `2786ms`，返回 `9` 个字符。正式安装包模型页显示小时版模型已保存并“连接可用”。

正式版本为 `0.1.20 (21)`，稳定签名、版本化 ZIP、发布验证、正式安装和三份主程序 SHA-256 一致性全部通过。

## 2. 运行环境与依赖

| 项目 | 实际值 |
| --- | --- |
| 日期 / 时区 | 2026-08-16 / Asia/Shanghai |
| Worktree / 分支 | `/Users/panghu/.codex/worktrees/voice-input-doubao-integration` / `codex/integrate-doubao-accessibility` |
| 基线 | `origin/main@f9c689c` |
| 豆包端点 | `wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async` |
| 资源 ID | `volc.seedasr.sauc.duration` |
| 正式安装 | `/Applications/VoiceInput.app`，`0.1.20 (21)` |

真实 Key 从本机 `0600` 生产配置只读取得，仅写入权限 `0600` 的唯一 `/tmp` 环境文件，进程结束后删除。测试不输出 Key、音频、转写正文或服务端原始错误。

## 3. 用例结果

| 用例 | 输入 / 预期 | 实际输出 | 耗时 / 退出 | 状态 |
| --- | --- | --- | --- | --- |
| UT-054 至 UT-060 / API-012 | 模型名、默认地址、供应商隔离、Gzip、帧、发送门禁、配置权限 | 最终完整核心 `249 通过，0 失败` | `0.46s` 增量 / `0` | 通过 |
| API-013 | 固定合成语音，16kHz PCM，`64438` bytes | 初始化 `220ms`；21 包；4 个增量事件；最终 9 字；总耗时 `2786ms` | 命令 `7.8s` / `0` | 通过 |
| API-014 | 千问 Realtime ASR 回归 | `created → updated → finished`；协议总耗时 `333ms` | `0` | 通过；后续改动未触及 ASR |
| API-015 | 千问 Flash 兼容回归 | 整合阶段三类格式均 HTTP 200；最终代码显式保持千问既有提示与协议 | `0` | 通过 |
| UI-063 | 最终正式安装包模型页 | 完整产品名与 `volc.seedasr.sauc.duration` 可见；密钥遮罩；已保存 | Computer Use / `0` | 通过 |
| UI-064 | 豆包真实链路 | 整合构建物理 Fn 录音已完成；最终相同 ASR 源码另以 API-013 和正式连接验证复验 | 无敏感正文 | 通过 |
| UI-065 | 正式发布 | 版本、稳定签名、ZIP、安装、三方哈希 | 全部一致 | `0` | 通过 |

![UI-063 - 正式安装包豆包 ASR 与改写连接](evidence/ui-model-connections-0.1.20.png)

## 4. Release 与一致性

| 检查 | 实际结果 |
| --- | --- |
| ZIP | `mac-app/dist/VoiceInput-0.1.20-arm64-20260816.zip`，`816098` bytes |
| ZIP SHA-256 | `5231909db9c4952c2ab0477f6706acd4d5d111f53f6f260b812e40425de52156` |
| 主程序 SHA-256 | `1a9c14e66bf25edb6424e3f5aba0251a5f535b645c5a300ad8a9cafa39b30d0f` |
| 一致性 | `dist`、ZIP 解包件、`/Applications` 完全一致 |
| 签名 | `VoiceInput Local Code Signing`；非 ad-hoc；指定要求不含 CDHash |

## 5. 异常、清理与未覆盖项

- 真实 ASR 环境文件首次清理写法被安全钩子拒绝，命令在联网前停止；改用针对单个已解析 `/tmp` 文件的普通删除后执行成功，没有扩大删除范围。
- 最终提示词与性能修复只影响豆包改写请求，未修改 ASR 协议、帧、鉴权或运行时分派。
- API-013 的临时音频目录由测试入口自动删除；临时 Key 环境文件由外围命令删除。
- 截图只包含遮罩后的安全文本栏，不含用户历史或转写正文。
- 本变更没有剩余失败、阻塞或未覆盖必需用例。
