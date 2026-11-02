# 状态圆点显示验证报告

2026-11-03。已实现并安装 **0.1.69 (69)**，自动退出旧应用并后台启动新应用。正式窗口左下角已经确认为纯绿色圆点；核心测试、签名、ZIP 与三份主程序一致性检查通过。系统页版本显示及交互检查仍待验收，不能视为完整发布验收通过。

## 范围和环境

- 独立工作区：`/Users/panghu/work/voice-input-status-dot-only`，分支 `codex/fix-sidebar-status-dot-only`。
- 从同步 main 创建，保留已安装 0.1.68 源码基线 `eaee38a`；其他工作区未改动。
- macOS 27.0.1 (26A434)，Apple Silicon，Swift 6.3.3。
- 修改：ContentView 侧栏与 ConfigurationStatusFooter 去掉可见文字及箭头，保留 8 pt 状态点、判断、提示及入口。侧栏点击区域 32×38 pt；配置页圆点带 8 pt 内边距。Info.plist 和发布脚本同时升级版本。
- 外部依赖为已有签名、安装文件系统与 macOS 原生应用。无新增凭据、模型请求、录音、权限变更或用量写入。配置参数及真实权限只用已有状态，不导出敏感值。

## 结果

| 用例 | 输入 / 预期 | 实际结果 | 状态 / 耗时 |
| --- | --- | --- | --- |
| DOT-01 | 当前全部就绪；侧栏只显示绿色圆点 | 正式安装版截图无文字、无箭头；AX 仍含状态名称和详细说明 | 通过；后台启动 2.165 s，截图读取 0.061 s |
| DOT-02 | 缺项为红色；判断不变 | 判断未修改；红色无文字组件渲染通过；未撤销真实权限测试侧栏红点 | 部分；包含在组件渲染内 |
| DOT-03 | ready / missing、明暗主题纯圆点 | 生产 SwiftUI 组件输出 14 张预览，包括四种状态主题；已查看浅色绿点和深色红点 | 组件验证通过；1.734 s；非原生配置页验收 |
| DOT-04 | 悬停提示和点击配置入口 | AX 中状态及说明存在；不执行无法保证后台的鼠标交互 | 交互阻塞；未执行 |
| REL-01 | 核心、签名策略、Release 成功 | 核心 467/467；安装后再次 467/467；签名策略及最终 Release 成功 | 通过；首次核心 31.864 s、安装后 1.094 s、签名策略 0.062 s、最终构建 11.651 s |
| REL-02 | ZIP 完整、三份版本哈希一致 | ZIP 检查与独立解包通过，解包、暂存、安装各自通过严格签名及发布校验 | 通过；打包安装共 0.536 s |
| REL-03 | 旧进程退出并后台重启新安装版 | PID 64892 正常 SIGTERM 退出，PID 67241 从正式路径运行；主页可读；Spotlight 仅 /Applications/VoiceInput.app | 通过；退出 0.110 s、后台启动 2.165 s |
| REL-04 | 系统页 0.1.69 (69) 与文件一致 | Bundle、校验脚本及 ZIP 名一致；当前真实页为主页，无法保证切系统页不抢焦点 | 原生系统页阻塞；未执行 |

自动检查记录的总耗时 **73.559 s**（含初次和最终构建，不含人工观察、阅读及编辑）。全部已执行脚本退出状态为 0；无测试失败。`git diff --check` 通过。

## 实际窗口证据

DOT-01：从正式安装版后台截取侧栏底部，源图 1960×1504，裁剪区域 `(0, 1344, 450, 160)`。不保存主内容、转写或整个窗口。截图仅裁剪、转 PNG，未改变颜色或内容。

![DOT-01 - 正式窗口左下角只有绿色圆点](evidence/native-sidebar-after.png)

AX 中的“已配置”是辅助阅读名称；截图中没有可见文字。脱敏结构记录位于 `evidence/native-status-accessibility.txt`。

## 组件证据

下面是生产组件离屏渲染，只证明组件的实际绘制；不能替代原生页面、缺项触发或点击验收。

![DOT-03 - 浅色已就绪只显示绿点](evidence/components/light-status-ready.png)

![DOT-03 - 深色缺项只显示红点](evidence/components/dark-status-missing.png)

## 安装一致性

版本与构建：`0.1.69 (69)`。ZIP：`VoiceInput-0.1.69-69.zip`。

三份主程序 SHA-256 均为：

`2df00e04f27fb9bb04628f766025268d863b2305bddc489de266519aa6a23e73`

- 构建包：`/Users/panghu/work/voice-input-status-dot-only/mac-app/dist/VoiceInput-0.1.69-69.noindex/VoiceInput.app`
- 独立解包：`/Users/panghu/work/voice-input-status-dot-only/mac-app/dist/VoiceInput-0.1.69-3puky_hv.noindex/VoiceInput.app`
- 正式安装：`/Applications/VoiceInput.app`
- 旧版备份：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.68-68-20261103-002236.app`

稳定签名为 `VoiceInput Local Code Signing`，严格签名校验及不依赖 CDHash 的指定要求检查通过。完成音和图标字节与旧安装一致。重启前检查当前模型页无待保存修改；只终止已核实完整路径的旧 PID，没有强制结束其他进程。

## 命令及记录

所有命令在上述独立工作区运行，明细及每步耗时分别记录在 `evidence/checks.json`、`final-checks.json`、`release-manifest.json`、`core-post-install.json`，各有对应日志。

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
zsh mac-app/scripts/test-signing-policy.sh
zsh mac-app/scripts/build-app.sh
zsh mac-app/scripts/verify-release-app.sh
zsh mac-app/scripts/render-model-usage.sh docs/changes/sidebar-status-dot-only/evidence/components
unzip -t mac-app/dist/VoiceInput-0.1.69-69.zip
zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app
git diff --check
```

ZIP 使用 `ditto -c -k --sequesterRsrc --keepParent` 创建，`ditto -x -k` 独立解包，完整参数见 manifest。程序复制到暂存目录校验后替换正式安装；构建副本移入 `.noindex`。后台启动使用 CUA 文档明确支持的 `cua.getApp`，没有鼠标、键盘或前台激活动作。

## 清理、限制与下一步

保留旧安装备份、独立解包及空暂存目录以便回退；这些位于 `.noindex`，不递归删除。Spotlight 查询只返回正式安装。未生成敏感配置文件、真实测试音频或云端测试记录。图片文件已检查可读取，三张报告图片不含私密正文。

无法确认原生鼠标、切页和悬停支持后台，因此跳过 DOT-04 和 REL-04；侧栏真实红点也未通过改变权限触发。用户保持后台操作的要求优先，不重复请求前台授权。下次用户自行打开系统页时，可继续后台读取版本；原生配置页和交互仍需对应条件下验收。当前不据此宣布完整发布验收通过，不创建 PR。


## 2026-11-03 继续 UI 验收和推送准备

本轮收到自动 UI 验收后推送代码的明确授权，继续验证同一 0.1.69 安装包，没有修改应用源码或重新发布版本。

| 用例 | 本轮输入与预期 | 本轮实际输出 | 耗时与退出状态 |
| --- | --- | --- | --- |
| DOT-01 | 从正式应用后台读取主页，状态只显示绿点 | 新截图再次确认无文字、无箭头；AX 仍保留状态名称及说明 | AX 读取 0.494 s；截图处理 0.092 s；工具成功 |
| REL-02 | 三份 Bundle 和主程序与已记录构建一致 | dist、解包、安装均为 0.1.69 (69)，SHA-256 一致；安装签名检查通过 | 0.133 s；退出 0 |
| REL-03 | 正式安装路径中仅一个运行实例 | PID 67241，正式路径确认 | 包含在上述脚本；退出 0 |
| API-01 | GitHub 仓库与推送权限可用 | 连接器确认私有仓库 Panghu98/VoiceInput，具备 push 权限；目标远端分支尚不存在 | 仓库查询所在工具批次 2.7 s，分支查询批次 2.1 s；工具成功 |
| DOT-04 / REL-04 | 自动悬停、点击和切换系统页 | CUA 原生输入说明未提供不抢焦点的保证；继续遵守后台限制，未执行 | 阻塞，未调用输入动作 |
| API-02 | UI 验收全部通过后推送 | 本地提交准备完成；发布门禁尚有未验收项，未推送、未创建 PR | 阻塞，未调用远端写入 |

![DOT-01 - 本轮后台复查纯圆点](evidence/native-sidebar-followup.png)

本轮 UI 读取和截图的计时合计约 0.586 s，文件与签名复核 0.133 s。GitHub 查询批次含并行工作，其耗时不重复累计为单用例总耗时。没有再次运行已经通过且代码未变的核心测试，也没有用旧图充当本轮截图。

无新录音、云端请求、配置或权限修改。新增截图只保留侧栏区域，完整原图未写入磁盘。未主动切换页面、移动鼠标、输入按键或激活窗口。待验收项仍为原生系统页版本、悬停与点击，以及真实缺项状态；组件预览不能代替这些检查。

GitHub 写入阻塞的依据为本工作区 `AGENTS.md`：只有本次修复要求的全部测试、真实集成验收和发布门禁均通过后，才可以推送该修复分支。用户本轮仍要求先完成 UI 验收，因此没有跳过该顺序。代码保留在本地修复分支，完成缺失验收后可直接继续推送。
