# 统计与录音设置留白验证报告

日期：2026-11-10。版本：0.1.79 (79)。代码、构建、打包和安装已完成；真实安装窗口交互仍待验收。

## 改动与环境

本轮针对用户提供的两张 0.1.78 截图调整内部密度。统计卡片标题与数值分行，数值 20 pt；两列等高。绘图区从 106 增高到 140 pt，Y 轴共用同一高度，选日模型详情从 16 增至 22 pt。统计区块间距 16、卡片内边距 14。

录音设置普通行至少 34 pt，带说明的 Fn 行至少 44 pt；标题与容器间距 8、分组间距 16、容器左右内边距 12 / 上下 10、麦克风内部间距 8。这些设置行调整仅影响录音页，模型和系统页沿用原值。

主窗口仍为 810×500，设置仍为 740×442。两页保留纵向滚动；设置标题和关闭按钮在滚动区外。默认视口下，图表下方详情和录音页末尾设置可能需要向下滚动。没有用裁切内容、缩小字号或删掉控制项换取一屏。

代码：`/Users/panghu/work/voice-input-compact-workbench`，`codex/feat-compact-workbench`，继续本话题设计迭代，没有改动其他工作区。环境：macOS 27.0.1 / 26A434 / arm64，沿用 Swift 6.3.3 和稳定本地签名。外部依赖和测试数据约定见 [test.md](test.md)。

## 验证结果

| 用例 | 结果 | 输入、实际输出与约束 |
| --- | --- | --- |
| UI-01 | 离屏常规及零用量通过，真实交互待验收 | 使用临时合成用量，浅色、深色、零用量图已检查。标题、总量和模型明细层级清楚；两张今日卡片等高；绘图区和 Y 轴同为 140。选日详情和统计说明仍在完整内容中。超长自定义代码、多模型极端组合未专项渲染。 |
| UI-02 | 离屏常规布局通过，硬件状态和真实滚动待验收 | 录音页初始设备读取状态、Fn 双行说明、按钮、开关和波形灵敏度保留。默认视口最下方一行可能超出，完整内容图确认其仍存在且没有重叠。真实设备切换、检测、错误反馈和键盘动作未执行。 |
| REL-01 | 通过 | 本次核心测试 523 通过、0 失败；Release、稳定签名、发布验证、ZIP 完整性通过；dist、ZIP 解包与安装副本主程序一致。 |
| UI-03 | 阻塞 / 待验收 | 用户截图为调整前 0.1.78 的真实参考。没有重启或对安装后的 0.1.79 执行点击、滚动；原生输入无后台保证。不能将离屏图或旧版截图作为本轮真实版本页、滚动和交互通过证据。 |

共生成 25 张生产视图离屏图片，全部通过 ImageIO 完整解码和 2× 尺寸校验。25 张中有两张更高的“完整内容”画布，用于看清默认视口下方的控件；它们不是应用窗口实际尺寸，也不能证明实际滚动行为。离屏 `layout.json` 的 scroll frame 不可靠，明确保持 `scrollGeometryReliable: false`。

独立的布局复查确认深色下分组与文字没有必须修正的问题；源码复查确认图表高度同源、录音页间距按 page 限定、滚动容器和末尾控件保留。没有运行会下载全局缓存的设计 launcher。

## 命令与耗时

| 检查 | 命令 | 耗时 | 退出 |
| --- | --- | --- | --- |
| release-build | `zsh mac-app/scripts/build-app.sh` | 14.865 秒 | 0 |
| render | `zsh mac-app/scripts/render-compact-workbench.sh /Users/panghu/work/voice-input-compact-workbench/docs/changes/relaxed-statistics-input/evidence/rendered` | 17.341 秒 | 0 |
| render-complete-content | `zsh mac-app/scripts/render-compact-workbench.sh /Users/panghu/work/voice-input-compact-workbench/docs/changes/relaxed-statistics-input/evidence/rendered` | 18.940 秒 | 0 |
| verify-dist | `zsh mac-app/scripts/verify-release-app.sh /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app` | 0.104 秒 | 0 |
| zip-create | `/usr/bin/ditto -c -k --sequesterRsrc --keepParent /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.79-79-macOS.zip` | 0.104 秒 | 0 |
| zip-integrity | `/usr/bin/unzip -t /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.79-79-macOS.zip` | 0.028 秒 | 0 |
| zip-extract | `/usr/bin/ditto -x -k /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.79-79-macOS.zip /Applications/.VoiceInput-install-0.1.79-lgduzwlq.noindex` | 0.010 秒 | 0 |
| verify-unpacked | `zsh mac-app/scripts/verify-release-app.sh /Applications/.VoiceInput-install-0.1.79-lgduzwlq.noindex/VoiceInput.app` | 0.084 秒 | 0 |
| core-after-package | `swift run --package-path mac-app VoiceInputCoreTests` | 0.749 秒 | 0 |
| image-check | `swift -e <ImageIO 解码与尺寸检查；完整参数见 evidence/release-delivery.json> docs/changes/relaxed-statistics-input/evidence/rendered` | 0.243 秒 | 0 |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0.098 秒 | 0 |

记录的检查累计 52.566 秒，不含编写、看图、文件替换及报告整理。第一轮生成 23 张，随后为检查默认视口下方的控件增加两张完整内容图，最终重新生成 25 张。该轮未发现构建或测试失败。全部日志及完整参数保存在 evidence。

## 画面证据

以下使用隔离配置、临时历史和合成用量。没有读取生产历史或发送模型请求；没有创建可见窗口、录音或主动注册全局输入。渲染进程的设备状态不作为真实麦克风验收。图中版本源于嵌入的本轮 Info.plist，不作为安装窗口版本证据。

![UI-01 - 默认主窗口内的统计布局](evidence/rendered/light-statistics.png)

![UI-01 - 完整统计内容，648×680 画布，非实际窗口](evidence/rendered/full-statistics-content.png)

![UI-02 - 默认设置视口内的录音设置](evidence/rendered/light-settings-input.png)

![UI-02 - 完整录音设置内容，596×620 画布，非实际窗口](evidence/rendered/full-input-content.png)

![UI-01 - 深色统计布局](evidence/rendered/dark-statistics.png)

![UI-02 - 深色录音设置](evidence/rendered/dark-settings-input.png)

## 发布、安装与清理

- Info.plist、验证脚本期望值、ZIP 名、发布与安装元数据均为 0.1.79 (79)。
- ZIP：`/Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.79-79-macOS.zip`。
- 安装：`/Applications/VoiceInput.app`。先验证 ZIP 解包副本，再替换原应用。
- 三个主程序 SHA-256：`8937d6a0739009bf49b769e6be4187bfd10f4c94dfc0c2c1abd4b9e514a2c0c8`。
- 上一版安装副本：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.78-78-20261110-003202.app`。
- 渲染脚本清理自身临时数据、随机 QA suite 和渲染临时可执行文件。发布验证资料保留在 `/Applications/.VoiceInput-install-0.1.79-lgduzwlq.noindex`，只含验证用图标等资料，不含生产数据；没有执行递归删除。
- 未修改生产配置，未强制重启应用，未推送或创建 PR。

## 待验收

用户已确认退出重开声流并进入统计页。待 Computer Use 恢复后，读取当前页面与版本，再检查统计图选日、录音页向下滚动到“波形灵敏度”、键盘导航和设置 → 系统的 0.1.79 (79)。真实麦克风、Fn 检测、权限变化和云端请求不在本轮已执行范围。

[查看前后对比与完整预览](preview.html)


## 2026-11-13 Computer Use 续验

用户要求通过 Computer Use 验证。本轮没有新增功能或修改生产代码，继续验证已实现并安装的 0.1.79 (79)，因此未额外增加版本号。

### 当前结论

- **安装副本通过复核**：Applications 与 dist 都是 0.1.79 (79)，主二进制 SHA-256 均为 `8937d6a0739009bf49b769e6be4187bfd10f4c94dfc0c2c1abd4b9e514a2c0c8`。
- **重开前的历史观察**：通过 `cua.listApps` 定位已运行的声流，再以 `app.getAXState({emit:false,disableDiffing:true})` 读取窗口。当时主页版本按钮为 0.1.78 (78)，不是本轮待验收的 0.1.79。AX 读取耗时 0.107 秒，成功。仅保留版本和页面类型，未输出或落盘近期输入正文。此结果不代表用户重开后的运行状态。
- **用户已完成准备，UI-03 仍阻塞**：用户随后明确确认“已退出重开声流，并进入统计页”。重新检查当前工具清单，仍没有 Computer Use 原生应用读取、交互或截图能力；插件检索也未找到相关连接入口。因此尚未读取重开后的页面或版本，不再将等待用户重开列为阻塞原因。

### 本轮新执行检查

| 检查 | 命令 | 耗时 | 退出 |
| --- | --- | --- | --- |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0.126 秒 | 0 |
| zip-integrity | `/usr/bin/unzip -t /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.79-79-macOS.zip` | 0.031 秒 | 0 |
| core | `swift run --package-path mac-app VoiceInputCoreTests` | 3.119 秒 | 0 |

核心测试本轮为 523 通过、0 失败。上述检查共 3.276 秒，另有只读 AX 检查 0.107 秒；不含准备、用户等待和报告记录。旧构建测试记录不代替本次结果。

### 截图、清理与未覆盖项

此前读到的主页含近期输入，因此当时没有保存界面截图。用户重开并进入统计页后，由于工具不可用，本次也没有取得截图或执行原生界面用例；界面用例耗时与退出状态不适用。不能用离屏图替代真实界面证据。助手没有激活、点击、滚动、重启、录音或改变生产配置；用户自行完成了重开和切页，无需还原应用状态。保留脱敏日志与 [UI 状态记录](evidence/computer-use-2026-11-13/ui-status.json)。

待 Computer Use 恢复后，从用户已打开的统计页继续后台读取和截图；无需再次要求用户重开。随后验证录音页滚动到底、键盘导航及设置 → 系统版本。点击、滚动和键盘输入仍须先确认支持后台操作。真实界面截图须保存到本仓库 evidence 并在本报告内嵌。
