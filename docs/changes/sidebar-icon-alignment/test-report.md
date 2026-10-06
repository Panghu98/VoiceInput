# 侧栏图标左对齐验证报告

2026-10-06，macOS 27.0.1 / arm64。最终版本 0.1.45 (46) 已安装到 `/Applications/VoiceInput.app`，普通启动、无 QA 参数。

## 改动与实际边界

在原生 Label 内固定 20 pt 图标列，并修正主页、历史、手掌符号的内部侧边距；不改文字布局、列表行边距或选中背景。新分支 `codex/fix-sidebar-icon-alignment` 先同步 origin/main，再快进到已安装 UI 的 496567c 源码基线。

本轮使用既有 SwiftUI/AppKit/WindowServer、Computer Use 权限及稳定签名身份 VoiceInput Local Code Signing。无新增账号、密钥或环境变量，不录音、不请求云端模型、不执行跨应用输入。完整依赖与清理约定见 [test.md](test.md)。正式数据只比较散列，不输出正文。

## 用例与结果

| 用例 | 输入/操作 | 预期 | 实际 | 状态/耗时 |
|---|---|---|---|---|
| UI-1 | 正式安装系统页，切换录音与输入页；对比七个图标 | 可见字形左缘对齐，文字与选中背景保留，导航正常 | 两次页面切换及截图正常；像素测量见 alignment-review.json | 通过；截图与页面切换调用共 1.37 s |
| UI-2 | 最终普通启动系统页 | 只读显示 0.1.45 (46) | 截图显示 0.1.45 (46)，AX 确认版本与构建 | 通过；包含在上述 1.37 s 内 |
| UT-1 | 本轮核心、简洁设置和签名策略检查 | 不回归 | 核心 335 项通过，0 失败；两项脚本通过 | 通过；0.67 s |
| REL-1 | Release、验证、ZIP、解包、安装 | 稳定签名，版本/hash 一致 | 全部命令退出 0，三处主二进制 SHA-256 相同 | 通过；构建 9.50 s，其他发布命令 0.43 s |

计时为对应工具或命令耗时，不是产品性能指标。已记录最终验证执行时间合计 11.97 s，不含人工审查、首次候选验证及工具间等待。

## 截图证据

UI-1 改前，正式安装 0.1.44 (45)。图标可见左缘不一致。

![UI-1 - 修改前系统页](evidence/before.jpg)

UI-1 / UI-2 最终正式安装，系统项选中，并确认版本。

![UI-1 UI-2 - 最终系统页](evidence/after.jpg)

UI-1 切换到录音与输入，检查波形图标选中、齿轮未选中时的对齐。

![UI-1 - 最终录音与输入选中](evidence/input-selected.jpg)

AX 证据见 [after-ax.txt](evidence/after-ax.txt) 和 [input-selected-ax.txt](evidence/input-selected-ax.txt)。图片均为真实 Computer Use 截图，可渲染且不含真实转写、历史正文或凭据。

## 可见字形测量

[alignment-review.json](evidence/alignment-review.json) 对真实截图逐行测量。最终系统页七个图标可见左缘均为 x=41 px。切换录音与输入选中后为 [41,41,41,41,42,41,40] px，误差在 JPEG 抗锯齿和选中字重导致的 ±1 px 范围内。修改前后七行文字首个可见像素及垂直位置不变；系统页选中背景仍为 x=20、y=590、宽409、高63 px。UI-1 通过。

## 命令与发布校验

命令在 `/Users/panghu/.codex/worktrees/mac-native-ui/voice-input` 执行。完整结构化记录见 [build-checks.json](evidence/build-checks.json) 和 [release-checks.json](evidence/release-checks.json)。本轮新跑结果，不复用旧测试。

| 检查 | 命令 | 退出码 | 秒 |
|---|---|---|---|
| core | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 0 | 0.58 |
| concise-settings | `zsh mac-app/scripts/test-concise-settings.sh` | 0 | 0.03 |
| signing-policy | `zsh mac-app/scripts/test-signing-policy.sh` | 0 | 0.06 |
| build | `zsh mac-app/scripts/build-app.sh` | 0 | 9.5 |
| verify-dist | `zsh mac-app/scripts/verify-release-app.sh /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app` | 0 | 0.11 |
| zip-create | `ditto -c -k --sequesterRsrc --keepParent /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.45-46.zip` | 0 | 0.07 |
| zip-integrity | `unzip -t /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.45-46.zip` | 0 | 0.02 |
| zip-unpack | `ditto -x -k /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.45-46.zip /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-Sidebar-jt6hwgvr.noindex` | 0 | 0.01 |
| verify-unpacked | `zsh mac-app/scripts/verify-release-app.sh /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-Sidebar-jt6hwgvr.noindex/VoiceInput.app` | 0 | 0.1 |
| stage | `ditto /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app /Applications/.VoiceInput-sidebar-stage.app` | 0 | 0.0 |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0 | 0.12 |

ZIP 为 `/Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.45-46.zip`。dist、ZIP 独立解包和正式安装主二进制 SHA-256 均为 `e4f68fe2c258b7edc142c936c4c049332941dbaf7dcc66ea0f065325e3584833`。验证脚本预期、Info.plist、ZIP 名和真实设置页均为 0.1.45 (46)。

## 失败修正、清理与未覆盖

首个候选只固定图标列，实测可见图标左缘仍相差 7 px，未通过要求。之后修正 SF Symbols 内部侧边距，重新构建、签名、打包、安装并截图。首次候选证据以 preliminary- 前缀保留，不能替代最终结果。

[final-state-checks.json](evidence/final-state-checks.json) 确认正式偏好、模型配置、统计和历史文件散列均未变化。应用正常运行，Spotlight 仅有 `/Applications/VoiceInput.app`。旧正式包、候选包和解包目录保留于 .noindex 路径，可恢复，未删除用户数据。

本轮验收本机现有浅色界面、固定侧栏字体和选中/未选中状态。未切换系统主题或系统文字大小；未重新测试录音、云端识别及上一轮浮层滚动，这些不属于当前改动。
