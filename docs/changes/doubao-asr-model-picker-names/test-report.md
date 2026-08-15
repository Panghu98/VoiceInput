---
change_id: doubao-asr-model-picker-names
status: 验证中
updated_at: 2026-08-15
---

# 豆包 ASR 配置与模型具体名称测试报告

## 1. 结论

- 核心协议、配置持久化和模型名称测试在同步最新 `origin/main` 后新鲜执行，当前 `220/220` 通过；完整 VoiceInput Release 目标及豆包集成测试目标编译通过。
- 已从本机生产配置确认小时版模型和非空豆包 Key，并通过受限临时环境文件完成 API-013：真实初始化响应 `227ms`，最终转写总耗时 `2742ms`，返回 `9` 个字符；未输出 Key、音频或正文，临时文件已自动清理。
- 千问 ASR 与千问 Flash 真实回归已通过；隔离 QA 构建中豆包模型列表、默认地址、密钥隔离和具体名称已通过真实窗口 AX 验证。
- 正式稳定签名前三次因登录钥匙串锁定返回 `errSecInternalComponent`；用户解锁后第四次构建成功。版本 ZIP、解包验证、正式安装和三方主二进制 SHA-256 一致性均通过，当前 `/Applications/VoiceInput.app` 为 `0.1.18 (19)`。

## 2. 运行环境

| 项目 | 实际值 |
| --- | --- |
| 日期 / 时区 | 2026-08-15 / Asia/Shanghai |
| 系统 | macOS arm64，本地登录图形会话 |
| 分支 | `codex/feat-doubao-asr-models`，隔离 worktree |
| Swift 配置 | SwiftPM Release |
| 变更前版本 | `0.1.17 (18)` |
| 豆包端点 | `wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async` |
| 豆包资源 | `volc.seedasr.sauc.duration` |

## 3. 外部依赖与配置状态

| 依赖 | 变量 / 配置 | 状态 | 敏感数据处理 |
| --- | --- | --- | --- |
| 豆包 ASR | `VOICEINPUT_DOUBAO_ASR_API_KEY` | 本机生产配置已选小时版模型且 Key 非空；API-013 通过，UI-064 待合并构建 | 运行时生成权限 `0600` 的临时环境文件，完成后自动清理；不输出 Key、音频或正文 |
| 千问 Realtime ASR | 本机模型配置 | API-014 通过 | 只输出事件类型和耗时 |
| 千问 Flash | 本机模型配置及忽略文件内 `VOICEINPUT_*` | API-015 通过 | 不输出 Key 或正文 |
| macOS UI / Bundle | `/Applications/VoiceInput.app` | 正式安装 `0.1.18 (19)`；等待用户最终界面确认 | 截图能力不可用，未伪造图片证据 |
| 登录钥匙串 | `VoiceInput Local Code Signing` | 用户解锁后签名通过 | 不读取、导出或记录私钥与口令 |

## 4. 已执行用例

| 用例 | 输入与命令 | 预期 | 实际输出 | 耗时 / 退出 | 状态 |
| --- | --- | --- | --- | --- | --- |
| 基线 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 既有测试通过 | `189 通过，0 失败` | `41.78s` / `0` | 通过 |
| TEST-001 / UT-054 至 UT-060 / API-012 | 同一核心测试入口 | 模型元数据、跨供应商密钥隔离、Gzip、帧、响应、发送门禁、配置权限通过 | `220 通过，0 失败` | `10.49s` / `0` | 通过 |
| 编译 VoiceInput | `swift build --package-path mac-app -c release --product VoiceInput` | 应用层协议分派、验证器和设置页可编译 | `Build of product 'VoiceInput' complete` | `8.8s` / `0` | 通过 |
| 编译 API-013 入口 | `swift build --package-path mac-app -c release --product VoiceInputDoubaoASRIntegrationTests` | 真实测试入口可编译 | 构建完成 | `4.4s` / `0` | 通过 |
| API-013 豆包 ASR | 从本机生产配置只读取得已确认的豆包 Key，写入权限 `0600` 的唯一临时环境文件后运行正式入口；固定合成语音 `64438` bytes | 真实握手、初始化响应、非空最终转写；不输出秘密或正文 | 初始化响应 `227ms`；`21` 个音频包；`4` 个增量事件；最终 `9` 个字符；服务总耗时 `2742ms`；临时目录自动清理 | 命令总耗时 `7.72s` / `0` | 通过 |
| API-014 千问 ASR | 现有协议脚本、本机生产配置 | created → updated → finished | 三事件依次通过；协议总耗时 `457ms` | `1.2s` / `0` | 通过 |
| API-015 千问 Flash | 三类 formatting cases，`qwen-flash` | HTTP 200；关闭 thinking；结构与语义保护通过 | ordered / unordered / single 全部 HTTP 200；请求总耗时 `3423ms` | `6.6s` / `0` | 通过 |
| UI-063 模型列表 | 隔离 QA App，Computer Use AX | 列表含产品名和精确 ID；跨供应商清空 Key | 千问与豆包两项均完整展示；选择豆包后地址切换、Key 为空、状态为“未配置”，改写仍为千问 Flash | 交互通过 / `0` | 部分通过：截图阻塞 |
| Release 稳定签名 | 解锁后重新执行 `mac-app/scripts/build-app.sh` | 使用稳定身份构建 `0.1.18 (19)` | `VoiceInput Local Code Signing` 签名成功；Bundle `3168 KB` | `1.6s` / `0` | 通过 |
| UI-065 发布验证 | `verify-release-app.sh` 分别验证 dist、ZIP 解包件和安装包 | 版本、图标、稳定签名和指定要求通过 | 三份均通过；指定要求为 Bundle ID + 证书根且不含 CDHash | 每份小于 `1s` / `0` | 通过 |
| UI-065 ZIP | `ditto` 创建并用 `unzip -t` 检查 `VoiceInput-0.1.18-arm64-20260815.zip` | ZIP 完整且解包 App 可验证 | 无压缩数据错误；解包签名和版本通过 | `0.4s` / `0` | 通过 |
| UI-065 安装一致性 | 备份旧包后以 `ditto` 安装同一构建；比较三份主程序 | dist、ZIP 解包、`/Applications` 哈希完全一致 | 三份 SHA-256 均为 `81e202f3a3d3c7f4bb1176c729698992f3f51c1ac6ddae5e04a92996f80c4f0e`；安装版本 `0.1.18 (19)` | `0.6s` / `0` | 通过 |

## 5. 约束检查

- 豆包请求使用 `X-Api-Key`、资源 ID 和独立追踪头，不携带千问 `Authorization` / `OpenAI-Beta`。
- 跨供应商切换会恢复目标默认地址并清空未保存密钥；同模型重选保留草稿。
- 豆包二进制响应错误对外只保留错误类别或错误码，诊断日志不写入服务原文、Key、音频或转写正文。
- 集成入口运行时生成固定非敏感中文语音，转换为 16 kHz / 16-bit / 单声道 PCM，完成或失败后删除唯一临时目录。
- `.env.integration.example` 仅记录变量名和非敏感资源说明；本次真实值从已有生产配置只读取得，仅写入权限 `0600` 的唯一临时环境文件，并随临时目录自动清理。
- UI 修正后再次运行完整核心测试，仍为 `220 通过，0 失败`；`git diff --check` 通过。

## 6. 异常、清理与未覆盖项

- 初次完整 App 编译发现验证器引用了不存在的错误枚举成员；改用现有 `unsupportedRealtimeASRModel` 后重新编译通过。
- 一次只读环境检查命令被本地安全钩子误判为重定向写入并在执行前拒绝；未发生文件修改，随后用只读取变量名的方式确认配置状态。
- 两次尝试用 `/dev/fd` 和 `/dev/stdin` 直接传递环境内容时，Swift 的文件读取在联网前失败并返回“未知错误”；上游写入端出现 BrokenPipe。随后改用权限 `0600` 的唯一临时文件执行，真实 API 通过且临时目录自动清理。
- `/tmp/voiceinput-doubao-afconvert-probe.aiff` 和 `.wav` 是用于验证系统音频转换格式的固定非敏感临时探针；正式集成入口使用唯一临时目录并自动清理。
- Computer Use 能读取真实窗口无障碍树但本次返回的截图对象为空；因此 UI-063 没有伪造或补写截图，按仓库硬约束把图片证据记为阻塞。
- 旧正式包 `0.1.17 (18)` 已备份到忽略的发布目录 `mac-app/dist/VoiceInput-0.1.17-18-backup-20260815.app`；需要回滚时可恢复。
- 正式 ZIP 位于 `mac-app/dist/VoiceInput-0.1.18-arm64-20260815.zip`。
- 待执行：合并构建上的 API-014、API-015、UI-064，以及正式安装包模型列表与系统页版本的最终界面确认。

## 7. 下一步

1. 将本分支与豆包改写、辅助功能重启变更整合到最新主干，并统一递增最终版本。
2. 在合并后的正式安装包执行千问回归、UI-064 真实录音、模型列表和系统版本验收。
3. 使用 Computer Use 保存不含密钥和真实正文的模型列表、录音状态和系统版本截图，并内联到报告。
