# 模型三字段外置验收

2026-11-05，正式安装版本 **0.1.74 (74)**。源码、自动检查、签名、打包、安装及后台重启已完成。用户随后允许必要前台交互。ASR 编辑、空值拒绝和保存通过，但 UI-ASR-PROTOCOL 发现只切协议不启用保存，新增三个回归测试均失败，转入 0.1.75 修正；未推送 GitHub。

## 本轮范围与环境

继续工作区 `/Users/panghu/work/voice-input-model-entry`、分支 `codex/feat-manual-model-config` 的未完成模型配置任务。当前用户明确要求模型 code、Base URL、API Key 全部放在外层；已将 SecureField 和密钥帮助移出折叠组，仅 ASR 协议保留“协议选项”，LLM 不再有空折叠组。没有改云端请求、鉴权、ASR 报文、存储和音频。

macOS 27.0.1（26A434），Apple Silicon，Swift 6.3.3，Release；VoiceInput Local Code Signing。真实依赖和用例见 [test.md](test.md)。本轮没有新云端请求、账号、权限或环境变量；先前云端联调留在 [0.1.72 报告](test-report-0.1.72.md)，不计入本轮执行结果。[两家协议说明](protocol-notes.md) 核对了官方文档，并与实际适配代码对应。

## 本次验证记录

| 用例 / 需求 | 输入和预期 | 实际输出 / 退出状态 | 耗时 |
| --- | --- | --- | --- |
| CORE-01 / REQ-001~003 | 手动模型、协议、配置保存重载、错误路径和既有核心回归 | 508 通过，0 失败；exit 0 | 2.415 s |
| CLIENT-01 / REQ-001~003 | 实际客户端的可控响应、模型标识、用量及错误回调 | 13 通过；网络调用 0；exit 0 | 1.523 s |
| REL-01a / REQ-005 | 签名策略、正式 Release、验证脚本 | 均通过；稳定本地签名；exit 0 | 0.057 / 13.344 / 0.112 s |
| REL-01b / REQ-005 | ZIP 完整性、全新解包及校验、同构建安装 | ZIP 10 项，dist/解包/安装 SHA-256 相同；exit 0 | 打包 0.244 s；安装 0.362 s |
| REL-01c / REQ-003~005 | 正常退出旧进程、后台启动与配置保持 | 正常退出 0.102 s；当前 PID 15465，单实例；配置文件和 7 项偏好未变，8 个客户端源码摘要未变 | 启动读取 3.201 s；复核 0.069 s |
| UI-READ / REQ-005 | 实际安装的启动页、当前运行版本和配置状态 | AX 读到主页、1 个主窗口、0.1.74 (74)、已配置；不作为模型页验收 | 含于启动读取 |
| UI-03 / REQ-004~005 | 模型页两组 code / Base URL / API Key 均可见，密钥遮罩，截图展示 | 等待用户打开实际模型页；未验证 | 待定 |
| UI-INPUT / UI-SYSTEM | 原生输入、折叠、保存重开和“设置 → 系统”版本 | 未验证；原生操作没有后台保证，不能用源码或主页观察替代 | 未执行 |

本轮自动脚本共 18.126 s，另有后台启动读取 3.201 s。日志、命令和单项计时见 evidence-v74。

## 正式构建一致性

- 版本 / 构建：源 Info.plist、验证脚本、dist、ZIP 解包、安装与主页版本均为 0.1.74 (74)；系统设置页待验收。
- ZIP：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.74-74.zip`。
- ZIP SHA-256：`b1e538800b194ecb819d0bc8fe561b5344fb42cb0d1bd746f28d01dc822ff6bd`。
- dist：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.74-74.noindex/VoiceInput.app`。
- 解包：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.74-unpacked-e_6_bgmh.noindex/VoiceInput.app`。
- 三份主程序 SHA-256：`9846a50b817f8591d84855a07030fd5d53fafa914ab93315f226aa3be92a880c`。
- 旧版本可恢复副本：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.73-73-20261105-223144.app`。
- Spotlight 仅有 `/Applications/VoiceInput.app`；构建、解包及备份位于 .noindex 目录。

## 命令和清理

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
zsh mac-app/scripts/test-model-usage-clients.sh
zsh mac-app/scripts/test-signing-policy.sh
zsh mac-app/scripts/build-app.sh
zsh mac-app/scripts/verify-release-app.sh <dist-or-unpacked-or-installed-app>
```

ZIP 使用 ditto、zipfile.testzip 及全新解包验证。安装先校验暂存包、SIGTERM 等待原进程退出、保留旧包后替换正式路径，再由 CUA getApp 后台启动。未强杀、未修改模型配置、未采集音频。本轮无自动化失败。原生截图只保留无密钥和转写正文的安全画面；待模型页实际观察后补齐截图证据。

项目 AGENTS.md 要求所有必需验收通过后才可推送。原生输入与系统页仍未验收，当前分支保留，未推送或创建 PR。
