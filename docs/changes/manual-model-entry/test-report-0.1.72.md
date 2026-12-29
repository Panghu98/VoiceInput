# 手动模型配置与侧栏修复验收

日期：2026-11-05。状态：**已构建、打包、安装并后台重启 0.1.72 (72)；核心与已授权真实服务联调通过，原生点击验收仍阻塞。尚未推送 GitHub 或创建 PR。**

## 范围与环境

- 独立工作区 `/Users/panghu/work/voice-input-model-entry`，当前分支 `codex/feat-manual-model-config`。已先同步 origin/main；保留已安装 0.1.71 对应源码基线 `142f74d`。侧栏单独修复分支 `codex/fix-sidebar-hit-area`，提交 `fa692f9`，作为本次模型配置实现的前置依赖。原工作区和旧功能工作区未修改。
- macOS 27.0.1（26A434），Apple Silicon；Swift 6.3.3，Swift Package Release。固定签名身份 VoiceInput Local Code Signing。
- 主侧栏与设置侧栏保持 42 pt 行高，整行矩形加入点击区域；未调整版面。模型 code、服务地址与 API Key 可直接输入；内置项通过“填入常用配置”提供。
- LLM 接入 OpenAI Chat Completions；自定义模型或第三方网关只发送基本字段。原厂内置模型保留既有专用参数。ASR 明确选择千问实时或豆包实时协议，支持手动 code / 资源 ID、URL、Key；**不代表任意 WebSocket、HTTP ASR 或其他厂商报文已被适配**。
- 配置沿用 version 1 的 model-config.json。自定义 ASR 保存 protocol；旧已知模型推断原协议。旧提示词、导入导出、阶段独立保存与 0600 权限保留。
- 依赖和授权详见 [test.md](test.md)。当前保存配置只读；真实服务仍为用户此前授权的豆包 ASR 与 Seed 2.0 Mini，各一次。固定测试输入为此前确认的合成语音/文本，不录麦克风；密钥、原始响应、转写正文均不写报告和证据。

## 本次验证结果

| 用例 / 需求 | 输入及预期 | 实际结果与退出状态 | 耗时 |
| --- | --- | --- | --- |
| CORE-01，REQ-001/002/003 | 旧配置、自定义 code、ASR 协议、持久化/导入导出、地址、原子保存、请求字段、错误分支 | **508 通过，0 失败**，exit 0 | 10.115 s |
| CLIENT-01，REQ-001/002/003 | 内置及自定义 LLM 的成功、非 JSON、缺计量、HTTP 错误、超时、取消；检查真实客户端请求中的 code、回调次数 | **13 通过**，exit 0；URLProtocol 可控响应，网络调用 0，不算真实服务联调 | 1.38 s |
| BUILD-01 | 所有 Swift Package 产品，包括两个集成测试可执行文件 | Release 全部编译通过，exit 0 | 9.816 s |
| LIVE-01a，REQ-002/003 | 已保存豆包配置重新以手动 code/协议构造并序列化；一次合成音频请求，固定短句匹配 | **通过**，2.187875 s 音频，服务返回 2.187 s；用量回调 1 次；exit 0 | 请求 0.796 s |
| LIVE-01b，REQ-001/003 | 已保存 Seed 2.0 Mini 以手动 code 构造并序列化；一次固定文本请求，真实客户端解析和计量 | **通过**，输入 790、输出 26、总计 816 token；用量回调 1 次；exit 0 | 请求 0.869 s |
| LIVE-01c | 真实测试统计与生产隔离，临时音频/日志/用量清理 | 序列化相等、隔离模型 2 个、生产统计字节未变；exit 0 | 联调用例体 2.835 s，含编译脚本 4.051 s |
| REL-01a | 签名策略、正式 Release 构建、验证脚本 | 全部通过，exit 0；0.1.72 / 72，稳定签名 | 0.057 / 12.1 / 0.089 s |
| REL-01b | ZIP 完整性、全新解包并验证、dist/解包/安装主程序哈希 | 全部通过，ZIP 10 项；三份主程序相同，exit 0 | 打包 0.211 s，安装 0.337 s |
| REL-01c | 自动退出旧进程、后台启动、同版本单实例、配置保持 | 正常退出 0.11 s；CUA getApp 后台启动约 5.08 s；PID 87889；配置与 7 项偏好摘要一致 | 复核 0.072 s |
| UI-01a | 正式安装主页后台读取、窗口、侧栏与主页版本 | **通过读取**：主页选中、4 个导航入口、1 个主窗口、版本 0.1.72 (72)；附当前截图 | 启动及读取约 5.3 s |
| UI-HIT-01 / UI-01b，REQ-004/005 | 点击行的图标、文字、空白边缘和上下留白；模型输入、协议切换、保存验证重开；系统页版本 | **阻塞**：工具未说明原生点击/输入/滚动可保证后台执行，因此未执行；静态代码和主页截图不替代此验收 | 未执行 |
| MIC-READ-01 | 排查真实主页“输入设备不可用”，只读 Core Audio 枚举 | **通过**，当前输入设备 0 个，系统默认不可用；未录音、未修改默认设备 | 用例体 0.058 s，脚本 2.164 s |

末轮核心、客户端、全产品构建、联调、签名、正式构建、验证、打包安装、复核与设备只读检查合计约 40.4 s，另有 CUA 启动和读取约 5.3 s。初次编译、排查和人机交互时间不计入此合计。每项计时和退出状态在 evidence 的 JSON / log 中。

## 真实界面证据

UI-01a：从 `/Applications/VoiceInput.app` 后台启动并读取真实窗口。截图在内存中裁掉包含最近转写的下半部分再保存；显示的是主页和侧栏，**不是模型设置页交互证据**。

![UI-01a - 0.1.72 正式安装主页后台截图](evidence/installed-home.png)

当前红点对应系统无输入设备。Core Audio 只读复核也为 0 个设备，模型配置文件和已检查偏好未改变。本次云端 ASR 使用合成音频，因此通过联调不代表本机麦克风可用。

## 发布一致性

- 真实安装路径：`/Applications/VoiceInput.app`。
- 版本 / 构建：源 Info.plist、verify-release-app.sh、dist、ZIP 解包、安装 Info.plist 与主页读到的版本一致，均为 **0.1.72 (72)**；“设置 → 系统”页面仍待真实点击验收。
- ZIP：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.72-72.zip`。
- ZIP SHA-256：`8546e222fe2c5444a80bf36160051ac3dad3497b749a0f9d24ced2ff165bccb8`。
- dist：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.72-72.noindex/VoiceInput.app`。
- 全新解包：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.72-unpacked-8akvy49j.noindex/VoiceInput.app`。
- dist / 解包 / 安装主程序 SHA-256：`2956259e0da212f4bc098f8bcb293723c0d7b69f7b35685309ae264f8a95a1c9`。
- 旧版可恢复副本：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.71-71-20261105-092126.app`。
- Spotlight 当前仅返回 `/Applications/VoiceInput.app`；构建、解包和旧包副本位于 `.noindex` 目录。

## 命令与清理

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
swift build --package-path mac-app -c release
zsh mac-app/scripts/test-model-usage-clients.sh
zsh mac-app/scripts/test-model-usage-clients.sh --live --config "$HOME/Library/Application Support/VoiceInput/model-config.json"
zsh mac-app/scripts/test-signing-policy.sh
zsh mac-app/scripts/build-app.sh
zsh mac-app/scripts/verify-release-app.sh <dist-or-unpacked-or-installed-app>
zsh mac-app/scripts/test-microphone-devices.sh
```

ZIP 用 ditto 生成、zipfile.testzip 检查并全新解包。安装先验证临时包，再 SIGTERM 等待已核对路径的旧进程退出，保留旧包后替换正式路径；未强杀。启动用 CUA getApp 的后台能力；只执行 AX 读取和截图，不执行原生点击或键盘输入。测试临时目录由脚本 defer/trap 清理，生产配置仅比较摘要，未持久保存原始敏感值。

## 过程异常与验收边界

- 新增契约初次编译失败是预期的实现前检查。第一轮实现 501 项通过；补充独立 ASR 编解码、豆包自定义资源持久化与第三方网关契约后，最终为 508 项。
- 原厂参数改为按原厂主机匹配后，5 个旧测试失败：测试用 example.com 地址却期望原厂参数。已改为原厂 URL 的纯请求构造测试，并为第三方网关添加独立无扩展字段测试；末轮全部通过。失败日志保留于 core-first-host-check.log。
- 真实联调只证明已授权豆包/Seed 服务；自定义未知模型、其他厂商网关、千问自定义模型及本机 HTTP/WS 服务没有对应真实服务测试凭据，未宣称可实际调用。协议形状与传参由核心/客户端测试覆盖。
- UI-HIT-01、模型表单操作和系统版本页仍待后台能力明确后的真实验收。用户要求全程后台，因此没有用可能抢焦点的动作试探，也没有反复请求前台权限。
- 仓库 AGENTS.md 明确要求“任一必需用例失败、阻塞或未验证时，必须保留分支并在测试报告中写明，不得创建 PR 或宣称修复完成”。本次所需原生 UI 尚未通过，**模型功能源码和证据保留在工作区，未推送、未创建 PR**；前置基线与侧栏修复有本地提交。
