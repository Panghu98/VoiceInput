# 主页侧栏颜色验收

2026-11-05，正式安装 **0.1.76 (76)**。本次要求已通过真实界面、核心回归及发布检查。应用已自动退出旧版本并重新启动，当前停留主页，主题恢复原浅色。

## 修改与范围

主页、统计、词典、历史的未选中文字和图标，从 Color.secondary 改为系统主文字色的 82% 不透明度。选中项保留主文字色、字重和底色；浅色与深色继续使用系统自适应颜色。源代码仅 ContentView.swift 一处表达式变化，模型、音频、输入和持久化代码摘要均保持。没有新增单元测试来重复这个颜色表达式。

本次独立分支 `codex/fix-sidebar-contrast` 由刚同步的 origin/main 创建，再快进到已发布的 0.1.75 源码 `33311d0`，避免回退现有功能。没有改动旧 worktree。版本及验证脚本同步递增。

## 环境和真实依赖

macOS 27.0.1 (26A434)，Apple Silicon，Swift 6.3.3，Release，VoiceInput Local Code Signing。当前外部边界为原生 SwiftUI/AppKit 窗口与本机签名安装，清单见 [test.md](test.md)。沿用用户允许必要前台点击的授权；后台读取和截图优先。

没有新增云端请求、账号、密钥或权限。主题曾通过实际设置切换到深色验收，随后还原浅色；原模型配置及七项偏好摘要均与开始前一致。截图只包含侧栏和系统页，没有转写正文或明文凭据。

## 结果

| 用例 | 输入 / 预期 | 实际结果及退出状态 | 耗时 |
| --- | --- | --- | --- |
| CORE-01 | 现有核心回归 | 511 通过、0 失败，exit 0 | 32.268 s |
| REL-01 签名 | 稳定本地签名策略 | 通过，exit 0 | 0.057 s |
| REL-01 构建 | 当前源码正式 Release | 通过，exit 0 | 25.292 s |
| REL-01 发布验证 | 版本、签名、资源和单实例 | 通过，exit 0 | 0.102 s |
| REL-01 ZIP / 安装 | ZIP 无损、全新解包及同构建安装 | 10 项完整；dist、解包、安装主程序摘要一致；exit 0 | 0.223 / 0.357 s |
| UI-01 浅色 | 四个菜单的文字和图标加深，选中态清晰 | 真实截图视觉检查通过 | 截图 0.116 s |
| UI-01 点击 | 统计与主页右侧空白都可导航 | 坐标 (360,397) / (360,303) 均导航成功 | 1.096 / 0.972 s |
| UI-02 深色 | 深色文字、图标、选中态清晰 | 实际切换主题并截图通过，随后恢复浅色 | 截图 0.554 s；恢复操作 2.372 s |
| UI-02 系统版本 | 安装包设置 → 系统显示真实只读版本 | 可见 0.1.76 (76)，与源码、脚本和 ZIP 一致 | 滚动与截图 1.726 s |
| PREF-01 | 配置、偏好与业务代码保持 | 配置和 7 项偏好摘要相同；仅 ContentView 源码改变；单实例 PID 20712 | 0.067 s |

验证窗口 23:31:48–23:37:44，共 356.0 s，包含构建、操作、截图检查和分析间隔。自动步骤累计 58.366 s。真实 UI 共 6 个检查通过，详细记录位于 evidence/ui-cases.json。

首次选择深色菜单时，工具提示应用状态变化，操作被中断；重新读取当前状态后再次选择成功。没有测试失败或必需阻塞项。未重新调用云端模型或测试录音硬件，因为此次仅修改导航颜色。

## 截图证据

UI-01，正式旧版调整前的侧栏：

![UI-01 - 调整前浅色侧栏](evidence/before-light.png)

UI-01，正式 0.1.76 主页选中，其他菜单文字与图标已加深：

![UI-01 - 调整后浅色侧栏](evidence/after-light.png)

UI-02，实际切换到深色后的侧栏，验收后已恢复浅色：

![UI-02 - 深色侧栏](evidence/after-dark.png)

UI-02，真实设置 → 系统的版本：

![UI-02 - 安装包版本 0.1.76 (76)](evidence/system-version.png)

## 发布一致性和清理

- ZIP：`/Users/panghu/work/voice-input-sidebar-contrast/mac-app/dist/VoiceInput-0.1.76-76.zip`。
- ZIP SHA-256：`7f6d1899ce00a033b49beef21dab0b59165cf56a5f9573e0827c0211fc4a5c6d`。
- dist：`/Users/panghu/work/voice-input-sidebar-contrast/mac-app/dist/VoiceInput-0.1.76-76.noindex/VoiceInput.app`。
- 全新解包：`/Users/panghu/work/voice-input-sidebar-contrast/mac-app/dist/VoiceInput-0.1.76-unpacked-pp11fahu.noindex/VoiceInput.app`。
- 三份主程序共同 SHA-256：`d4ab50858b4eb69055267d248a1373290aeb3623aaf12b56d607fdbb1fc9f0b7`。
- 旧版可恢复备份：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.75-75-20261105-233319.app`。
- Spotlight 仅索引 `/Applications/VoiceInput.app`，其余包保留于 .noindex 目录。

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
zsh mac-app/scripts/test-signing-policy.sh
zsh mac-app/scripts/build-app.sh
zsh mac-app/scripts/verify-release-app.sh <dist-or-unpacked-or-installed-app>
git diff --check
```

ZIP 使用 ditto 打包及解包、zipfile.testzip 检查；安装前校验暂存包，SIGTERM 等待旧进程退出后备份并替换正式路径，再通过 CUA 后台启动。没有强杀或修改用户数据。本次没有遗留必需验收项。

修复提交 `e93f445ae36bd4e5b4384a598a50eb4cae4038a3` 已推送到 `codex/fix-sidebar-contrast`，推送退出 0，远端摘要一致。分支：https://github.com/Panghu98/VoiceInput/tree/codex/fix-sidebar-contrast 。未修改远端 main。
