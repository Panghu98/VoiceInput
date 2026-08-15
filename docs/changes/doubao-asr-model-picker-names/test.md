---
change_id: doubao-asr-model-picker-names
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 已批准
updated_at: 2026-08-14
---

# 豆包 ASR 配置与模型具体名称测试设计

## 1. 范围与环境

- 验证模型元数据、供应商安全切换、豆包二进制协议、千问兼容、真实云端 ASR、原生设置界面和正式发布。
- 单元测试使用固定非敏感 JSON/二进制夹具和临时配置，不连接网络。
- 豆包真实集成使用 `.env.integration.local` 中的新版控制台 API Key；脚本运行时生成固定非敏感中文语音，不保留音频或正文。
- 正式 UI 验收使用本次安装到 `/Applications/VoiceInput.app` 的 Release 包；截图不得出现密钥或真实转写正文。

## 2. 需求与覆盖

| 需求 | 风险 | 用例 |
| --- | --- | --- |
| REQ-001 | 只有选项无真实配置；默认模型变化 | UT-054、UT-055、API-012、UI-063 |
| REQ-002 | 帧错误、音频乱序、没有最终结果、失败仍改写 | UT-056 至 UT-059、API-013、UI-064 |
| REQ-003 | 列表只显示简称或 ID 与请求不一致 | UT-054、UI-063 |
| REQ-004 | 跨供应商复用密钥、旧配置损坏、千问/reasoning 回归、发布不一致 | UT-055、UT-060、API-014、API-015、UI-063、UI-065 |

## 3. 外部依赖矩阵

| 依赖 | 用途 | 环境 / 端点 | 账号或数据 | 权限 | 所需变量 / 配置 | 敏感性 | 确认状态 | 副作用与清理 | 用例 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 火山引擎豆包语音 | 豆包真实协议与转写 | `wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async` | 新版控制台 API Key；运行时生成固定中文语音 | 必须开通 `volc.seedasr.sauc.duration` | `VOICEINPUT_DOUBAO_ASR_API_KEY`；非敏感默认地址和资源 ID 固化在脚本 | Key、音频、转写敏感 | 未确认；当前阻塞 API-013、UI-064 | 少量计费额度；会话结束；临时音频删除；无远端持久数据 | API-013、UI-064 |
| DashScope Realtime ASR | 千问回归 | 生产配置 WSS | 本机现有配置 | 既有模型权限 | `~/Library/Application Support/VoiceInput/model-config.json` | Key、音频、正文敏感 | 已确认 | 会话结束，无持久副作用 | API-014 |
| DashScope 改写 | reasoning 与结构回归 | 生产 HTTPS | 现有固定非敏感测试文本 | 既有模型权限 | `.env.integration.local` 现有 `VOICEINPUT_*` 文本变量 | Key 与正文敏感 | 已确认 | 无持久副作用 | API-015 |
| macOS 图形、麦克风与音频 | 设置和真实输入 | 当前登录会话、正式安装包 | 运行时固定非敏感语音 | 麦克风、辅助功能；不改 TCC | 无 | 截图和音频敏感 | 已确认；豆包 Key 仍阻塞真实输入 | 退出 App、停止播放、删除临时音频 | UI-063 至 UI-065 |
| 本地文件与 Bundle | 配置、发布和安装 | 临时目录、dist、ZIP、`/Applications` | 同一构建 | 当前用户写入、稳定签名身份 | 现有签名策略 | 密钥文件敏感 | 已确认 | 临时文件删除；保留正式 App 和 ZIP | API-012、UI-065 |

### 真实豆包执行前确认清单

- `.env.integration.local` 中存在非空 `VOICEINPUT_DOUBAO_ASR_API_KEY`，但任何命令和报告不得输出其值。
- 该 Key 已开通 `volc.seedasr.sauc.duration`，允许少量按时长计费调用。
- 网络允许访问 `openspeech.bytedance.com`；无需代理或额外地域参数。
- 接受测试脚本生成固定非敏感中文音频，并在结束后删除临时文件。
- 验收信号为握手成功、初始化响应可解析、至少一个非空最终转写、退出 `0`；不在报告记录正文。

在用户确认并本地配置前，API-013 与 UI-064 必须记为“阻塞”，不得用 Mock 替代。

## 4. 单元用例

### UT-054 模型元数据与具体名称

- 边界：`ASRModel`、`RewriteModel`。
- 步骤：读取支持列表、默认模型、供应商、默认地址和 `selectionLabel`。
- 预期：ASR 仅含受支持千问与豆包；默认仍为千问；四个可选模型的标签均含产品名和精确 raw value。
- 自动化：`swift run --package-path mac-app -c release VoiceInputCoreTests`。

### UT-055 安全切换与请求鉴权

- 边界：`ASRModelSwitchPolicy`、`ModelValidationRequestBuilder`。
- 步骤：千问切豆包、豆包切千问；分别构建请求。
- 预期：跨供应商更新默认地址、清空 Key；请求分别只含本供应商鉴权头；豆包含资源、请求、连接和序列头，不含 Bearer；千问保持现有查询参数和头。

### UT-056 Gzip 与豆包客户端帧

- 边界：`DoubaoGzip`、`DoubaoASRFrameBuilder`。
- 步骤：固定 JSON 和 PCM 做压缩往返；构建初始化、普通音频和最后音频帧。
- 预期：字节头、flags、serialization、compression、payload size 和大端编码准确；解压还原输入。

### UT-057 豆包服务端响应与错误解析

- 边界：`DoubaoASRFrameParser`。
- 步骤：解析初始化 ACK、增量、最终、错误、截断和未知压缩帧。
- 预期：分别映射 ready / partial / completed / failed；异常输入抛出稳定错误且不越界。

### UT-058 豆包音频分包与结束顺序

- 边界：`DoubaoRealtimeASRSendGate`。
- 步骤：在 ready 前后追加跨 100ms 边界 PCM，请求结束与取消。
- 预期：初始化前不发音频；按顺序输出 3200 字节包；仅最后真实音频包带 final；迟到音频丢弃。

### UT-059 服务事件到最终结果状态

- 边界：豆包事件的 ready、partial、completed、failed 决策。
- 步骤：输入空 ACK、增量文本、最后文本、空最后响应和错误。
- 预期：只在最终非空文本时成功；空最终结果失败；失败不产生可改写文本。

### UT-060 配置兼容与阶段独立保存

- 边界：`LocalModelConfigurationStore`。
- 步骤：加载旧千问 JSON；保存豆包 ASR；重载并检查改写阶段和权限。
- 预期：旧配置无迁移可读；豆包 raw value 持久化；改写保持 `qwen-flash`；目录/文件 `0700 / 0600`。

## 5. 脚本化集成用例

### API-012 豆包配置真实文件往返

- 命令：核心测试命令。
- 输入：临时文件、占位 Key、公开模型 ID 和地址。
- 预期：JSON 往返、阶段隔离和权限通过；退出 `0`。
- 证据：记录用例结果、总耗时和清理。

### API-013 豆包真实流式 ASR

- 命令：`swift run --package-path mac-app -c release VoiceInputDoubaoASRIntegrationTests -- --env .env.integration.local`。
- 输入：从本地环境读取 Key；脚本生成固定中文语音并转为 16 kHz PCM；报告只记录字节数和字符数。
- 预期：真实握手与初始化成功；按时发送音频；收到至少一个非空最终结果；使用 `volc.seedasr.sauc.duration`；退出 `0`。
- 约束：连接 `12s`、最终结果 `20s`；记录首个结果、最终结果与总耗时；删除临时音频，不打印 Key、音频或正文。

### API-014 千问 Realtime ASR 回归

- 命令：`swift mac-app/scripts/verify-asr-realtime-protocol.swift --config <本机模型配置>`。
- 预期：现有 Qwen session 创建、更新与结束通过；退出 `0`；无持久副作用。

### API-015 千问 Flash 非思考改写回归

- 命令：现有 `VoiceInputRewriteIntegrationTests` formatting cases。
- 预期：HTTP 2xx、`enable_thinking=false`、无 reasoning、四字段与语义保护通过；退出 `0`。

## 6. UI 用例

### UI-063 模型名称与安全切换

- 前置：正式安装包；使用临时 `--qa-model-config`，只含占位 Key。
- 操作：打开模型页；展开 ASR 与改写 Picker；选择豆包，再切回千问；观察字段、状态和 VoiceOver 标签。
- 检查点：选项与选中态显示产品名和 ID；豆包选择后地址正确、密钥为空、状态未保存；保存前临时磁盘仍为旧配置；长名称无横向溢出。
- 证据：`mac-app/qa/doubao-asr-model-picker-<version>-20260815.png`，内联报告；屏幕截图能力不可用时按硬约束记阻塞。

### UI-064 豆包真实录音闭环

- 前置：正式安装包、隔离豆包配置、真实 Key、麦克风授权、固定非敏感合成语音。
- 操作：验证豆包连接并保存到隔离配置；主页开始录音；播放固定语音；结束并等待最终结果。
- 检查点：浮层出现增量文字；最终结果非空；轻量改写只在 ASR 最终完成后执行；失败不调用改写、不产生历史。
- 证据：不截图正文；保留遮挡正文的状态截图，报告只记录事件顺序、字符数和耗时。
- 清理：退出 QA App、删除隔离配置/历史/音频；不修改生产配置。

### UI-065 Release 与版本一致性

- 操作：核心与真实 API 回归、Release 构建、验证脚本、ZIP 完整性、安装、SHA-256；打开“系统”。
- 检查点：界面、Bundle、脚本、ZIP 和安装包使用同一递增版本；dist 与安装主程序哈希相同；签名有效。
- 证据：系统页截图内联报告。

## 7. 夹具、清理与证据

- 固定二进制帧由测试代码生成，不保存服务端真实正文。
- 合成语音和 PCM 位于唯一临时目录，测试结束移入废纸篓或安全删除；失败时也执行清理。
- `.env.integration.local` 保持忽略；`.env.integration.example` 仅列变量名和非敏感说明。
- 每项记录输入类别、预期、实际、约束、耗时、退出状态、异常和清理结果。
- Computer Use 截图必须存在、可渲染、无秘密，并以相对 Markdown 图片语法内联到 `test-report.md`。

## 8. 批准

| 项目 | 状态 |
| --- | --- |
| 文档状态 | 已批准 |
| 评审人 | 用户 |
| 更新日期 | 2026-08-14 |
| 批准依据 | 用户回复“开始执行”；缺少的豆包真实配置已明确标记为阻塞而非猜测 |
