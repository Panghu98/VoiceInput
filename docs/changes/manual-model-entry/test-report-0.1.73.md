# 手动模型输入优先验收

2026-11-05。已构建、打包、安装并后台重启 **0.1.73 (73)**。当前表单改为手动输入优先；必需原生点击与输入验收仍阻塞，尚未推送 GitHub 或创建 PR。

## 本轮范围

用户再次明确希望填写模型 code 和 Base URL 即可。本轮延续 `codex/feat-manual-model-config`，在 `/Users/panghu/work/voice-input-model-entry` 修改 SettingsView：移除“填入常用配置”菜单；两个阶段的首要字段统一为“模型 code”和“Base URL”；API Key、ASR 协议、密钥帮助及移除操作放入默认折叠的“连接选项”。已有密钥和协议沿用，手改 code / URL 不触发预设切换。

新服务需要鉴权时仍应在连接选项填写有效 API Key；ASR 服务仍需匹配现有千问或豆包实时协议。本轮没有新增协议、变更请求、存储或采集音频。8 个客户端/配置相关源文件摘要与安装前一致。0.1.72 的真实云端联调证据保存在 [上一版报告](test-report-0.1.72.md)，不作为本轮新执行结果。当前轮未发送云端请求，避免重复计费。

macOS 27.0.1（26A434），Apple Silicon，Swift 6.3.3，Release。真实依赖与用例计划见 [test.md](test.md)。固定签名 VoiceInput Local Code Signing；无新增账号、权限或环境变量。原工作区未修改。

## 本轮验证

| 用例 / 需求 | 输入及预期 | 实际结果与退出状态 | 耗时 |
| --- | --- | --- | --- |
| CORE-01，REQ-001/002/003 | 既有与手动模型契约，临时配置保存/读取和协议、URL、code、Key 隔离 | 508 通过，0 失败；exit 0 | 2.76 s |
| CLIENT-01，REQ-001/002/003 | 内置/自定义模型可控响应、错误和计量；不访问网络 | 13 通过，网络调用 0；exit 0 | 1.454 s |
| REL-01a，REQ-005 | 签名策略、Release 构建、发布脚本 | 全部通过，稳定签名；exit 0 | 0.059 / 12.59 / 0.102 s |
| REL-01b，REQ-005 | ZIP 完整性、全新解包验证、同构建安装 | ZIP 10 项，校验通过；dist/解包/安装哈希相同；exit 0 | 打包 0.216 s，安装 0.366 s |
| REL-01c，REQ-003/005 | 自动退出旧进程、后台启动、配置与偏好不变 | 正常退出 0.104 s；当前 PID 13864，单实例；配置文件与 7 项偏好摘要一致 | 复核 0.07 s |
| UI-READ-01，REQ-005 | 真实安装主页后台读取、版本和配置状态 | 主页选中、版本 0.1.73 (73)、1 个主窗口、已配置；只读观察通过，截图见下方 | 首次启动读取 8.25 s 超时；再次读取 0.64 s 成功 |
| UI-02，REQ-004 | 模型页默认两个输入框、展开/折叠、键入粘贴、密钥保持、保存重开及无预设菜单 | 阻塞：原生点击/输入/滚动不能保证后台执行，未操作；构建通过不代表此项通过 | 未执行 |
| UI-SYSTEM，REQ-005 | 设置 → 系统显示运行 Bundle 的 0.1.73 (73) | 阻塞：同上，主页版本不能替代系统页验收 | 未执行 |

本轮自动脚本合计 17.617 s，另有 CUA 启动和读取约 9.2 s。每项命令、退出状态及时间见 evidence-v73 的 JSON / log。没有为这次可逆的字段布局变更添加只重复实现的测试。

## 真实界面证据

UI-READ-01：正式 `/Applications/VoiceInput.app` 后台启动。只保存主页上半部，截图在内存裁掉最近转写区域后写入磁盘。图中已就绪状态为本轮实际观察；此图不是模型页的交互验收。

![UI-READ-01 - 0.1.73 正式安装主页](evidence-v73/installed-home.png)

## 发布一致性

- 版本 / 构建：`0.1.73 (73)`；源 Info.plist、验证脚本、dist、ZIP 解包、正式安装和主页版本一致。
- ZIP：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.73-73.zip`。
- ZIP SHA-256：`1b70d5fe29b86eb52b58c2f0e2c4be2ffabdc0615491ab22f7ce2c2b2bd779af`。
- dist：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.73-73.noindex/VoiceInput.app`。
- 解包：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.73-unpacked-j78n74d0.noindex/VoiceInput.app`。
- 三份主程序 SHA-256：`4debde50760e9215eb066305283dc4764bb3b3c6ba577b9ebf6162f7d226c370`。
- 旧版备份：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.72-72-20261105-221946.app`。
- Spotlight 仅发现 `/Applications/VoiceInput.app`，发布包/解包/恢复副本在 .noindex 目录。

## 命令、清理和未完成项

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
zsh mac-app/scripts/test-model-usage-clients.sh
zsh mac-app/scripts/test-signing-policy.sh
zsh mac-app/scripts/build-app.sh
zsh mac-app/scripts/verify-release-app.sh <dist-or-unpacked-or-installed-app>
```

ZIP 使用 ditto 生成，zipfile.testzip 检查并全新解包。安装先验证临时包、SIGTERM 等待已核实路径的旧进程正常退出、保留旧包，再替换正式路径。通过 CUA getApp 后台启动，首次 AX 观察超时；进程已成功启动，第二次只读观察确认版本和主窗口，没有重复重启或强杀。模型文件、偏好摘要和 8 个客户端源码摘要均未变，测试临时目录自动清理。

原生点击和表单输入未执行，模型页的视觉布局、折叠、焦点和系统页版本仍待验收。没有使用可能抢焦点的操作试探，亦未用源码、历史截图或旧测试替代本轮真实界面验收。

仓库 AGENTS.md 要求“任一必需用例失败、阻塞或未验证时，必须保留分支并在测试报告中写明，不得创建 PR 或宣称修复完成”。因此当前功能源码和证据保留在工作区，尚未推送 GitHub。
