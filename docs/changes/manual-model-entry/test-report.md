# 手动模型配置最终验收

2026-11-05，正式安装版本 **0.1.75 (75)**。本次所需模型表单、侧栏点击、真实客户端联调与发布门禁全部通过。应用已自动退出旧版本并重新启动；用户无需手动重启。模型页实际截图如下。

## 范围、环境与授权

工作区 `/Users/panghu/work/voice-input-model-entry`，分支 `codex/feat-manual-model-config`。本次完成手动填写模型 code、Base URL、API Key，三字段全部在外层；仅 ASR 协议选项折叠。侧栏采用完整行的点击形状，主页、统计及设置侧栏均进行了坐标点击验收。本版不增加翻译。

macOS 27.0.1 (26A434)，Apple Silicon，Swift 6.3.3，Release，VoiceInput Local Code Signing。用户明确允许本次必要前台点击与输入，同时尽量后台；界面读取、截图保持后台。本次不更改系统权限或音频设备。

外部依赖、配置变量、权限和清理见 [test.md](test.md)。云端沿用已授权的当前豆包 ASR / Seed 2.0 Mini 配置，各一次固定测试，未使用第三方服务或真实麦克风录音。配置文件仅进程内读取，密钥不写入报告、日志或截图。

## 发现并修复的问题

0.1.74 的实际协议切换暴露：只改 ASR 协议时保存按钮仍禁用。原因是 RawRepresentable 提供的相等比较只比较 rawValue，遗漏 protocolKind，并会错误识别预设、丢失显式协议。新增 UT-MANUAL-19~21 后先复现 **508 通过、3 失败**，随后明确以 code 和协议共同实现相等比较及哈希。0.1.75 回归 **511 通过、0 失败**；原生 UI 实测只切协议后显示“未保存”且保存可用，原 code、地址和密钥保持。旧版本报告保留历史状态，不计入当前通过数。

## 自动与真实边界验证

| 用例 / 需求 | 输入和预期 | 实际输出 / 退出状态 | 耗时 |
| --- | --- | --- | --- |
| CORE-01 / REQ-001~003 | 手动模型、协议切换、保存重载、错误路径及既有回归 | 511 通过，0 失败；exit 0 | 16.955 s |
| CLIENT-01 / REQ-001~003 | 实际客户端可控响应、code 传递、用量和错误回调 | 13 通过；网络调用 0；exit 0 | 1.29 s |
| LIVE-01 ASR / REQ-002~003 | 当前豆包，合成“今天下午三点开会”，约 2.188 s | 固定短句匹配；服务计量 2.187 s；用量回调 1 次 | 0.689 s |
| LIVE-01 LLM / REQ-001~003 | 当前 Seed 2.0 Mini，同一固定文本 | 输出非空；790 输入 + 26 输出 = 816 token；回调 1 次 | 0.765 s |
| LIVE-01 隔离 | 两阶段统计写入临时存储，正式统计保持 | productionUnchanged=true，2 个临时模型；exit 0；临时音频、日志与统计退出清理 | 含准备 3.786 s |
| REL-01a / REQ-005 | 签名策略、Release 构建、发布验证脚本 | 全部 exit 0；稳定本地签名 | 0.058 / 13.396 / 0.111 s |
| REL-01b / REQ-005 | ZIP 完整性、全新解包、同构建安装 | ZIP 10 项无损；三份主程序 SHA-256 一致；exit 0 | 打包 0.248 s，安装 0.381 s |
| REL-01c / REQ-003~005 | 旧进程正常退出，当前安装包启动、配置和偏好保持 | PID 17133，单实例；配置文件和 7 项偏好摘要未变；0600；Spotlight 仅正式安装路径 | 复核 0.057 s |

本轮验证窗口：22:43:44 至 22:58:29（UTC+08:00），共 885.1 s，含构建、操作、截图检查与分析间隔。自动步骤共 36.282 s；UI 各项计时如下，含关联调用的条目不重复汇总。修复前失败回归另耗时 12.344 s，日志保留。

## 原生 UI 验收

以下均来自 `/Applications/VoiceInput.app` 的真实窗口。使用 CUA 点击或输入后读取新 AX 状态，并视觉检查截图。26 个检查全部通过，正式配置最终恢复为验收前的同一文件摘要。没有向合成草稿地址发送请求。

| 用例 | 结果 | 操作与读取耗时 | 检查点 |
| --- | --- | --- | --- |
| UI-PROTOCOL | 通过 | 2.849 s | 只改协议后出现未保存状态、保存启用；code、地址、密钥保持，未发送请求 |
| UI-ASR-DRAFT | 通过 | 2.330 s | 手填 ASR code 与地址可编辑；LLM 不变；草稿未保存或发送 |
| UI-ASR-EMPTY | 通过 | 2.358 s | 空模型 code 被拒绝，未覆盖已保存配置 |
| UI-ASR-SAVE | 通过 | 与空值检查合计 4.584 s | 还原 ASR 后保存，首尾空格被规范化；原地址和密钥保留 |
| UI-LLM-DRAFT | 通过 | 1.537 s | 手填改写 code 与地址可编辑；ASR 不变；未请求合成地址 |
| UI-LLM-SAVE | 通过 | 4.844 s | 还原改写模型后保存，规范化 code；原地址和密钥保留 |
| UI-REOPEN | 通过 | 1.889 s | 关闭再打开设置，两阶段已保存模型、地址保持；ASR 协议收起，密钥遮罩 |
| UI-SYSTEM | 通过 | 滚动、读取、截图 1.308 s | 正式安装包的设置 → 系统可见只读 0.1.75 (75)，与发布包相同 |
| UI-HIT-STATS-RIGHT | 通过 | 0.679 s | 点击截图坐标 360,397 的右侧空白并成功导航 |
| UI-HIT-主页-right | 通过 | 0.627 s | 点击截图坐标 360,303，核对页面已选中 |
| UI-HIT-统计-icon | 通过 | 0.775 s | 点击截图坐标 87,397，核对页面已选中 |
| UI-HIT-主页-icon | 通过 | 0.683 s | 点击截图坐标 87,303，核对页面已选中 |
| UI-HIT-统计-text | 通过 | 0.767 s | 点击截图坐标 151,397，核对页面已选中 |
| UI-HIT-主页-text | 通过 | 0.684 s | 点击截图坐标 151,303，核对页面已选中 |
| UI-HIT-统计-top | 通过 | 0.754 s | 点击截图坐标 260,361，核对页面已选中 |
| UI-HIT-主页-top | 通过 | 0.697 s | 点击截图坐标 260,267，核对页面已选中 |
| UI-HIT-统计-bottom | 通过 | 0.766 s | 点击截图坐标 260,431，核对页面已选中 |
| UI-HIT-主页-bottom | 通过 | 0.687 s | 点击截图坐标 260,339，核对页面已选中 |
| UI-HIT-SETTINGS-right | 通过 | 0.619 s | 设置侧栏 模型 行坐标 300,115 正确打开目标页面 |
| UI-HIT-SETTINGS-top | 通过 | 0.720 s | 设置侧栏 系统 行坐标 280,265 正确打开目标页面 |
| UI-HIT-SETTINGS-bottom | 通过 | 0.609 s | 设置侧栏 模型 行坐标 280,150 正确打开目标页面 |
| UI-HIT-SETTINGS-icon | 通过 | 0.578 s | 设置侧栏 系统 行坐标 68,299 正确打开目标页面 |
| UI-HIT-SETTINGS-text | 通过 | 0.610 s | 设置侧栏 模型 行坐标 130,115 正确打开目标页面 |
| UI-FIELDS | 通过 | 两次截图 0.635 / 1.248 s | 实际 ASR / LLM 截图确认三字段外置，密钥遮罩；仅 ASR 协议折叠 |
| UI-ASR-VALIDATE | 通过 | 9.062 s | 验证按钮在发送请求前拒绝空 ASR 模型 |
| UI-LLM-VALIDATE | 通过 | 0.470 s | 验证按钮在发送请求前拒绝空改写模型 |

UI-PROTOCOL 覆盖协议展开、切换、恢复；UI-FIELDS 覆盖折叠时密钥依然可见。两个连接按钮使用空 code 验证本地拒绝路径，正式网络成功路径由本轮 LIVE-01 通过实际客户端执行，测试统计隔离。

### UI-FIELDS / UI-ASR-SAVE：ASR 三字段外置

已保存豆包配置。模型 code、Base URL 和遮罩 API Key 直接显示；协议选项收起。

![UI-FIELDS - ASR 三字段可见且协议折叠](evidence-v75/models-asr.png)

### UI-FIELDS / UI-LLM-SAVE：轻量改写三字段外置

同样直接显示三字段，保留 OpenAI Chat Completions 兼容提示，无空折叠项。

![UI-FIELDS - 轻量改写三字段与协议提示](evidence-v75/models-llm.png)

### UI-HIT：点击行空白与边缘后正确导航

主页和统计分别实测文字、图标、右侧空白、上边缘和下边缘。设置侧栏另外验证 5 处；坐标及逐项结果见 ui-cases.json。截图裁去与检查无关的历史正文。

![UI-HIT - 点击主页下方留白后主页选中](evidence-v75/sidebar-home.png)

![UI-HIT - 点击统计右侧空白后统计选中](evidence-v75/sidebar-statistics.png)

### UI-SYSTEM：真实设置页版本

![UI-SYSTEM - 设置系统只读版本 0.1.75 (75)](evidence-v75/system-version.png)

## 正式包一致性

源 Info.plist、发布脚本期望值、dist、ZIP 解包、`/Applications/VoiceInput.app` 和真实“设置 → 系统”均为 **0.1.75 (75)**。ZIP 名 `VoiceInput-0.1.75-75.zip` 与之对应。

- ZIP：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.75-75.zip`。
- ZIP SHA-256：`4d8a23cb3ef99c3b582373e53da8dad8589d27df4c640beaba992060cb4c4818`。
- dist：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.75-75.noindex/VoiceInput.app`。
- 解包：`/Users/panghu/work/voice-input-model-entry/mac-app/dist/VoiceInput-0.1.75-unpacked-sx9k47o3.noindex/VoiceInput.app`。
- dist、解包、安装主程序共同 SHA-256：`6a9f1c033456717317c44ed268149d775b0403cdbd9efdb43c60abbdffe96075`。
- 可恢复旧包：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.74-74-20261105-224605.app`。
- 应用已自动重新启动，索引中只保留正式路径。构建、解包、备份均置于 .noindex 目录。

## 命令、证据与边界

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
zsh mac-app/scripts/test-model-usage-clients.sh
zsh mac-app/scripts/test-model-usage-clients.sh --live --config "$HOME/Library/Application Support/VoiceInput/model-config.json"
zsh mac-app/scripts/test-signing-policy.sh
zsh mac-app/scripts/build-app.sh
zsh mac-app/scripts/verify-release-app.sh <dist-or-unpacked-or-installed-app>
git diff --check
```

ZIP 使用 ditto 打包，zipfile.testzip 检查，再全新解包并运行发布脚本。安装先校验暂存包，SIGTERM 等待旧进程正常退出，保留旧包，安装同一构建，再通过 CUA 后台启动。

命令、逐项退出码、计时、失败与修复后的日志位于 evidence-v75。图片均来自实际窗口，只做无关区域裁剪；已核对可渲染且没有明文密钥或转写正文。保留 model-config.json 与原有 ASR/LLM 分离结构，没有第二份配置格式。

本次没有必需用例阻塞。未扩展验证其他 ASR 协议、任意第三方服务兼容性或麦克风声学效果，这些不属于本次修改。协议差异与官方来源见 [protocol-notes.md](protocol-notes.md)。后续推送仅包含当前任务的源码、测试和验收材料，旧工作区未改动。

提交前 `git diff --cached --check` 曾指出旧编译日志 4 行尾随空格，已仅清理这些行的末尾空白；复核通过。未改变日志诊断或源代码。

GitHub 已推送 `codex/feat-manual-model-config`，实现提交 `f5e456e3e6d3101eb2f2dc47d9e696e9f25a8ca0`；`git ls-remote` 核对远端一致，推送退出 0。分支链接：https://github.com/Panghu98/VoiceInput/tree/codex/feat-manual-model-config 。未修改远端 main。
