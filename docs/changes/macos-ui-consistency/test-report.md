# 验证报告

状态：**核心测试、构建、稳定签名、ZIP 与正式安装通过；最终收尾受锁屏阻塞。** 测试日期为 2026-10-06（Asia/Shanghai）。最终包的七种浮层状态及长文截图已观察；主窗口截图来自同版本的首轮构建，适用于未变的主窗口源码布局，但不能代替最终包系统页版本截图。已退出本轮 QA 进程，正式普通进程已确认运行且无 QA 参数；系统页版本截图、长文手动滚动和 Tab 焦点完整证据待解锁。可选临时清理被安全 Hook 拒绝，隔离数据保留。

## 运行环境与证据版本

- 工作树：`/Users/panghu/.codex/worktrees/mac-native-ui/voice-input`；基线提交 `64d11f9`。
- 系统：macOS `27.0.1`（`26A434`）、`arm64`；由 `sw_vers`、`uname -m` 回读。
- 正式旧版基线：`0.1.42 (43)`，主二进制 SHA-256 为 `11e7e9df9cb15db6be362b4e350a5668286e3c3a742464b3aa3efc1bc142545e`。
- 首轮构建：`0.1.43 (44)`，SHA-256 为 `b23cdbefd3d7e44afa98038bae21b5e18bfa86a8c54b13d03cd78ba77f17ca0d`。`ui-02-*`、`ui-03-*` 主窗口截图来自这一构建；记录保留在 `preliminary-build-checks.json`、`preliminary-release-checks.json`。
- 最终构建：`0.1.43 (44)`，SHA-256 为 `87eb8378be6cbf5da910ba4c4d708faf6342e925e6606ffee4e39a9c7b3f7433`。首轮后仅修正 `RecorderOverlayWindowController.swift` 的安全区域与初始窗口框，未改主窗口页面。`ui-01-*`（除明确标记 before 的图片）及 `ui-04-*` 浮层证据来自最终安装。
- 签名：本机 `local` 模式，稳定身份 `VoiceInput Local Code Signing`。测试目标始终是 `/Applications/VoiceInput.app`。
- 报告编写时实际打开全部内嵌截图检查可渲染性、可见内容及敏感信息。图片统一为实际 JPEG 编码的 `.jpg`，没有未遮蔽密钥、真实音频或用户真实输入正文；历史页使用应用内置演示数据。

## 外部依赖与配置状态

| 边界 | 用途、环境与配置 | 数据/权限 | 当前状态与清理 |
|---|---|---|---|
| AppKit、SwiftUI、WindowServer、Accessibility | 本机正式安装窗口、导航、浮层及主题 | 已有 Computer Use 权限；无需新增账号或变量 | 截图已保存；后续 Computer Use 返回锁屏，最终收尾阻塞 |
| 本机代码签名与安装 | 稳定身份签名，dist、解包、安装三份 App 验签 | 现有登录钥匙串；不读取私钥 | 最终包全部通过 |
| 隔离偏好 | `--qa-defaults-suite VoiceInputQA.MacUI.20261006` | 非敏感测试域 | 删除被安全 Hook 拒绝，测试域保留；未重试 |
| 隔离模型/历史/统计 | `--qa-model-config`、`--qa-history-file`、`--qa-statistics-file` 指向本轮临时目录 | 空模型凭据、固定验收文本和应用演示内容 | 无云端请求；隔离文件删除被安全 Hook 拒绝，保留 `.noindex` 目录 |
| 正式数据保持检查 | 正式偏好和文件 SHA-256 基线 | 只读哈希，不输出密钥或正文 | 已比对 19 个偏好键，18 个相同，仅主窗口侧栏几何变化；模型配置和每日统计文件哈希未变 |
| ASR、改写服务、真实麦克风、跨应用输入 | 不在本轮展示用例中调用 | 无测试账号或新密钥 | 不宣称真实 ASR、录音、重连或粘贴通过 |

隔离目录：`/var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-MacUI-82bby3i9.noindex`。参数及数据保持基线见 `evidence/qa-environment.json`。本报告只读取 QA 元数据和正式文件哈希，不读取正式配置正文。

## 需求、用例与结果

| 用例 | 需求 | 输入及预期 | 实际输出和约束检查 | 状态 | 耗时/退出状态 |
|---|---|---|---|---|---|
| UT-01 | REQ-1、2、3 | 最终源码运行现有核心测试，全部通过 | `335 通过，0 失败` | 通过 | 0.63 s / 0 |
| 静态文案约束 | REQ-2、3 | 运行既有文案/结构检查 | `UT-1 文案与结构约束通过（不替代真实 UI 验证）` | 通过，仅静态 | 0.02 s / 0 |
| UI-01 | REQ-1、3 | 最终包展示七状态和长文，外框稳定、无裁切，长文内部显示 | 八张截图均为 `656 × 348 px`，可见卡片约 `576 × 204 px`；边缘完整，长文尾行可见。未实测手动滚动 | 展示检查通过；手动滚动因锁屏阻塞 | 启动至截图合计 104.44 s；八次启动退出码均 0 |
| UI-02 | REQ-2、3 | 检查主页、四设置页、词典和历史布局及入口 | 首轮安装七页均有截图；词典添加固定词条可见，历史恢复演示并展开原声。最终仅改浮层承载，截图仍适用于同源主窗口布局；模型/系统下半部未覆盖 | 已见布局通过；最终系统版本截图阻塞；未见区域列为覆盖限制 | 单页/导航耗时未记录；Computer Use 无进程退出码 |
| UI-03 | REQ-2、3 | 浅/深主题与最小窗口检查 | 首轮浅色与深色可见，无截图内溢出；执行窗口收缩后截图尺寸为 `1960 × 1504 px`，没有独立窗口几何证明精确最小点数 | 同源布局的主题/可见区域检查通过；精确点数是测量限制 | 未记录 |
| UI-04 | REQ-1、3 | 重试按钮、键盘/Esc、正常启动及正式数据保持 | fixture 重试后状态保持；Tab 未见显式焦点；两次 Esc 后浮层关闭。QA 进程已退出，普通进程 69711 无 QA 参数；偏好 18/19 相同，仅侧栏几何变化，正式两文件哈希未变 | Esc/数据及普通进程检查有证据；系统页截图与完整键盘焦点阻塞 | 普通启动退出 0；耗时未单独记录 |
| REL-01 | REQ-4 | 新版本、稳定签名、Release、ZIP、三方哈希及最终系统页版本 | 最终包 `0.1.43 (44)`，三方哈希相同；首轮系统截图同版本。最终系统页版本截图仍需补拍 | 构建安装通过；最终 UI 版本门禁阻塞 | 最终发布命令合计 0.45 s，均退出 0 |

## 最终构建命令、耗时与退出状态

本表只使用最新 `build-checks.json` 与 `release-checks.json`，不复用首轮构建的耗时或哈希。命令从工作树根目录运行；相对 `mac-app/dist` 与 JSON 中绝对路径指向同一对象。

| 检查 | 命令 | 实际输出/约束 | 耗时 | 退出码 |
|---|---|---|---:|---:|
| 核心回归 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 335 通过，0 失败 | 0.63 s | 0 |
| 文案约束 | `zsh mac-app/scripts/test-concise-settings.sh` | 约束通过，不替代 UI | 0.02 s | 0 |
| 签名策略 | `zsh mac-app/scripts/test-signing-policy.sh` | 模式、时间戳、真实钥匙串解析和失败保护通过 | 0.06 s | 0 |
| Release 构建 | `zsh mac-app/scripts/build-app.sh` | 产品构建完成，Bundle 4124 KB，稳定签名、Info.plist 有效 | 7.82 s | 0 |
| dist 验证 | `zsh mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app` | 版本、资源、图标、稳定签名与 Info.plist 通过 | 0.12 s | 0 |
| 创建 ZIP | `ditto -c -k --sequesterRsrc --keepParent mac-app/dist/VoiceInput.app mac-app/dist/VoiceInput-0.1.43-44.zip` | 新版本 ZIP 生成 | 0.07 s | 0 |
| ZIP 完整性 | `unzip -t mac-app/dist/VoiceInput-0.1.43-44.zip` | 归档完整性通过 | 0.02 s | 0 |
| 独立解包 | `ditto -x -k mac-app/dist/VoiceInput-0.1.43-44.zip /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-ui-final-va05f26_.noindex` | 生成独立解包 App | 0.01 s | 0 |
| 解包验证 | `zsh mac-app/scripts/verify-release-app.sh /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-ui-final-va05f26_.noindex/VoiceInput.app` | 发布约束通过 | 0.11 s | 0 |
| 安装暂存 | `ditto mac-app/dist/VoiceInput.app /Applications/.VoiceInput-ui-stage.app` | 暂存复制成功 | 0.01 s | 0 |
| 正式安装验证 | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 六项发布检查通过 | 0.11 s | 0 |

最终测试/构建命令合计 **8.53 s**，发布命令合计 **0.45 s**，共 **8.98 s**。另有八次浮层启动至截图耗时 **104.44 s**，两类已记录时间合计 **113.42 s**。这些是已记录步骤的累计耗时，不是端到端墙钟时长；主窗口导航、人工图像检查及锁屏等待未完整计时。

历史基线测试另为 `335 通过，0 失败`、26.94 s、退出 0（`core-baseline.json` / `.log`）；仅用于说明基线，不计入本表最终验收。

## 最终发布一致性

| 对象 | 核对值 | 结果 |
|---|---|---|
| 最终 `/Applications/VoiceInput.app` 元数据 | 版本 `0.1.43`，构建 `44` | `release-checks.json` 与安装验证一致 |
| 发布脚本期望 | `0.1.43` / `44` | 验证通过 |
| ZIP 文件名 | `VoiceInput-0.1.43-44.zip` | 一致 |
| dist 主二进制 | `mac-app/dist/VoiceInput.app/Contents/MacOS/VoiceInput` | 下列共同 SHA-256 |
| ZIP 独立解包主二进制 | `VoiceInput-ui-final-va05f26_.noindex/VoiceInput.app/Contents/MacOS/VoiceInput` | 下列共同 SHA-256 |
| 正式安装主二进制 | `/Applications/VoiceInput.app/Contents/MacOS/VoiceInput` | 下列共同 SHA-256 |
| 实际系统页版本 | 首轮截图可见 `0.1.43 (44)`；最终同版本的截图未补拍 | 最终 UI 门禁因锁屏阻塞 |

最终三方 SHA-256：`87eb8378be6cbf5da910ba4c4d708faf6342e925e6606ffee4e39a9c7b3f7433`。

首轮可恢复备份：`/Users/panghu/Library/Caches/VoiceInput/release-backups/0.1.43-44-before-inset-fix.noindex/VoiceInput.app`。旧正式版备份：`/Users/panghu/Library/Caches/VoiceInput/release-backups/0.1.42-43-before-mac-ui.noindex/VoiceInput.app`。未执行回滚。

## UI-01 — 最终安装浮层

精确启动命令分别记录在 `evidence/overlay-results.jsonl`；每次均以 `open -n /Applications/VoiceInput.app --args` 加入隔离偏好/模型/历史/统计四组参数，再加入 `--waveform-preview --qa-recorder-state <状态>`。录音状态另以 `--qa-live-transcript` 注入固定非敏感文本。退出码仅表示 `open` 启动成功，不表示真实录音或模型请求成功。

八张截图的图像框统一为 **656 × 348 像素**。`overlay-geometry.json` 记录逐图哈希、像素边界和方法：普通错误卡为 `x=40, y=72, w=576, h=204 px`；其余七张包含约 1 px 材质描边，为 `x=39, y=71, w=578, h=206 px`。按每边 ±2 px 容差均符合相同的 `576 × 204 px` 可见卡片，在截图内位置一致、底部圆角完整。这里报告的是实际图像观察，**没有把它等同于已实测 NSPanel 的 328 × 142 pt**；截图框本身也不是按 2 倍比例推得的 `656 × 284 px`，未取得独立原生窗口几何验收。没有将分次 fixture 启动当作连续实际录音状态切换验收。

| 状态/输入 | 期望与实际检查点 | 启动至截图耗时 | 启动退出码 |
|---|---|---:|---:|
| `starting` | “正在准备”和提示完整；外框相同 | 9.77 s | 0 |
| `recording`，固定短句 | 标题、图标、波形、00:12 与文本显示完整；外框相同 | 24.55 s | 0 |
| `processing` | 系统进度指示与“正在处理”居中；外框未缩小 | 7.39 s | 0 |
| `completed` | “输入完成”与成功标识显示；外框未缩小；此状态不播放真实完成音 | 6.92 s | 0 |
| `cancelled` | “已取消”与取消标识显示；外框未缩小 | 6.66 s | 0 |
| `blocked` | “无法完成”与固定错误说明完整；无原先大卡片、底部条或截断 | 34.33 s | 0 |
| `microphoneUnavailable` | 错误说明、重试按钮完整；外框相同 | 9.18 s | 0 |
| `recording`，固定长段落 | 尾部“文字不会把整个窗口撑大。”可见，卡片未撑大；手动回滚/继续跟随尚未验证 | 5.64 s | 0 |

![UI-01 - 准备状态固定外框与完整提示](evidence/ui-01-starting.jpg)

![UI-01 - 监听短文本固定外框与底部圆角](evidence/ui-01-recording.jpg)

![UI-01 - 处理状态保留同尺寸外框](evidence/ui-01-processing.jpg)

![UI-01 - 完成状态保留同尺寸外框](evidence/ui-01-completed.jpg)

![UI-01 - 取消状态保留同尺寸外框](evidence/ui-01-cancelled.jpg)

![UI-01 - 普通错误完整显示且外框一致](evidence/ui-01-blocked.jpg)

![UI-01 - 麦克风错误和重试入口固定外框](evidence/ui-01-microphone-unavailable.jpg)

![UI-01 - 长文本尾部可见且不撑大外框](evidence/ui-01-recording-long.jpg)

## UI-02 — 首轮主窗口观察

本节所有截图来自首轮 `b23cdbef…` 构建，首轮至最终 `87eb8378…` 仅改原生浮层承载窗口，主窗口源文件未变化。因此这些截图仍是同源主窗口布局的有效证据，无需仅为构建哈希变化重拍全部页面；最终运行 Bundle 的系统页版本截图仍须单独补拍。普通启动已由最终进程检查确认，视觉门禁没有用进程证据代替。

主窗口启动精确参数在 `evidence/ui-launch-command.json`。图片原始尺寸均为 `1960 × 1504 px`，已逐张渲染检查。保存/验证模型、申请权限等有外部副作用的按钮未点击，不能从按钮可见推断功能或真实 API 通过。

### 主页与模型

选择主页后可见统一页标题、录音入口、原生输出模式与最近输入空态，没有原指标卡/装饰图标盒。模型页可见独立模型选择、空凭据、获取入口、高级连接、语法校验和提示词；ASR 未修改时保存按钮禁用。模型图下缘在提示词编辑器内，下半页保存/验证和配置文件入口还需滚动补证。

![UI-02 - 主页标题、输出模式与空态](evidence/ui-02-home.jpg)

![UI-02 - 模型独立表单和未配置状态](evidence/ui-02-models.jpg)

### 录音与输入、数据与隐私、系统

录音与输入页可见 Fn 快捷键、固定切换方式、监听状态、完成音和灵敏度。“已注册”只代表界面状态，不是实体 Fn 测试。隐私页的开关与文字分列，没有截图内重叠；云端删除文案没有在本轮通过服务请求验证。系统页可见主题、登录项、权限和只读版本 `0.1.43 (44)`；这是首轮安装的版本证据，最终安装仍需补拍，诊断区下缘仍需滚动观察。

![UI-02 - 录音与输入的快捷键和反馈布局](evidence/ui-02-input.jpg)

![UI-02 - 隐私开关与必要说明](evidence/ui-02-privacy.jpg)

![UI-02 - 首轮系统页版本0.1.43和构建44](evidence/ui-02-system.jpg)

### 词典与历史

隔离词典初始 3 个默认词条；添加非敏感词条“界面验收”后显示 4 个词条和“词条已添加”反馈。随后删除后，下一张历史页截图仍可见“词条已删除”反馈；未单独截图删除后的词典列表。历史页先显示空态，再通过“恢复演示内容”显示内置样例并展开原声对照。复制、恢复原声、撤销输入入口可见，但未据此宣称这些未记录操作全部通过。

![UI-02 - 隔离词典默认列表](evidence/ui-02-dictionary.jpg)

![UI-02 - 固定验收词条添加后列表与反馈](evidence/ui-02-dictionary-added.jpg)

![UI-02 - 历史空态及此前词条删除反馈](evidence/ui-02-history-empty.jpg)

![UI-02 - 恢复内置演示历史并展开原声对照](evidence/ui-02-history-populated.jpg)

## UI-03 — 首轮主题与窗口收缩

隔离设置选择“深色”后，系统页实际呈深色，文字与控件可读；此前浅色截图提供对照。窗口收缩检查后未见截图内横向溢出，但图片尺寸仍为 `1960 × 1504 px`，没有独立原生窗口框数据，不能仅凭文件名声明精确 `980 × 700 pt` 最小尺寸验收。主窗口源文件未变，无需仅因最终重构建重复全部主题截图；精确窗口几何与未见滚动内容保留为覆盖限制。

![UI-03 - 隔离主题选择深色后的系统页](evidence/ui-03-system-dark.jpg)

![UI-03 - 窗口收缩检查后的可见布局](evidence/ui-03-minimum-window.jpg)

## UI-04 — 最终浮层操作与限制

- 在麦克风错误 fixture 中点击“重试”后，状态仍保持错误；`ui-04-microphone-retry-fixture.txt` 的 AX 树仍有错误标题及重试按钮。这符合展示入口阻断真实录音的设计，不是一次真实麦克风重连。
- 执行 Tab 后截图没有可辨认的显式焦点环，因此不把完整键盘聚焦或 Return 激活标为通过。
- 错误 fixture 按 Esc 后，`ui-04-microphone-escape.txt` 只剩主窗口 AX 树，浮层已关闭；监听 fixture 按 Esc 后 `ui-04-recording-escape.txt` 同样只剩主窗口。两次仅证明最终展示状态的 Esc 收起。
- 本轮 QA 进程 `68626` 已按精确 QA 参数确认并终止；`open /Applications/VoiceInput.app` 返回 0。`final-runtime-check.json` 随后确认正式进程 `69711` 运行且无 QA 参数，版本 `0.1.43 (44)`、主二进制哈希与最终包一致。进程证据不替代系统页版本截图，该截图仍因锁屏不能取得。正式偏好/文件比较与保留式收尾见下节。

![UI-04 - 麦克风错误重试及键盘检查截图，未见显式焦点环](evidence/ui-04-microphone-keyboard.jpg)

## 展示 fixture 与真实能力边界

`--qa-recorder-state` 要求同时传入 `--waveform-preview` 和 `VoiceInputQA.*` 域。它只驱动界面状态，阻断录音开始/结束、重试、快捷键触发、完成音和其他自动 QA 完成路径；不进入 ASR、改写、粘贴或历史完成流程。偏好域不隔离模型和历史文件，因此启动始终另外传入三个隔离文件参数。

这些截图证明真实 macOS 窗口里呈现了固定测试状态，不证明实际麦克风、Fn 事件、模型服务、完成提示音或其他应用的文本写入。静态回归审查未发现模型保存/验证/凭据/主题绑定丢失，首页与历史动作保留，完成音单次门控仍在；此结论不替代未执行的交互和真实边界验证。

## 异常、修复、阻塞与恢复

### 首轮失败：浮层底部裁切 — 已修复并复验

首轮实际监听截图底部圆角被裁切。原因定位在 titled NSPanel 与 NSHostingView 的默认安全区域/初始窗口框：隐藏标题栏并不自动消除其布局影响。最终设置 `hostingView.safeAreaRegions = []`，并在装入内容后显式固定初始 `panel.setFrame(...)`；重建、重新签名、重新 ZIP、安装并验签后，七状态和长文截图的底部均完整。这里保留失败证据，不将首轮当作一次全通过测试。

![UI-01 - 首轮监听底部裁切失败，供对照最终完整圆角](evidence/ui-01-recording-before-inset-fix.jpg)

### 系统锁屏 — 最终收尾阻塞

主线程 Computer Use `getApp` 返回锁屏，并提示自动解锁无法解锁（`locked` / `automatic unlock could not unlock`）。已向用户请求解锁；没有绕过锁屏或据静态代码推断 UI 完成。恢复条件是用户解锁 macOS，随后重新取得真实窗口。

### 数据保持与收尾 — 已记录，保留临时文件

`evidence/cleanup-checks.json` 记录：

- 19 个正式偏好键中 18 个匹配；唯一变化为 `NSSplitView Subview Frames main, SidebarNavigationSplitView`，属于窗口/侧栏几何。没有新增键，不能写成全部偏好不变。
- 正式 `model-config.json` 和 `daily-character-statistics.json` 都存在且哈希未变；未输出内容。
- Spotlight 结果只有 `/Applications/VoiceInput.app`；安装主二进制仍为最终 `87eb8378…`。
- 已停止精确识别的 QA 进程 `68626`，普通 `open /Applications/VoiceInput.app` 返回 0。随后 `final-runtime-check.json` 确认正式进程 `69711` 无 QA 参数，版本/构建/主二进制哈希均与最终发布一致；系统页版本视觉验证仍被锁屏阻塞。
- 临时目录删除操作被 PreToolUse 安全 Hook 拒绝（`shutil_rmtree` / destructive-command hook）。没有绕过或重试。QA 目录、QA suite、两次独立解包目录及旧签名备份均保留；隔离目录和备份使用 `.noindex`，不影响当前正式安装。删除属于可选清理，不再要求用户批准这一步。

恢复后按顺序完成：

1. 在最终 `/Applications/VoiceInput.app` 检查长转写手动滚动及回到底部，保留截图；补重试按钮的 Tab 焦点证据。
2. 取得已确认普通运行的最终安装窗口，打开系统页补拍 `0.1.43 (44)`。不要用首轮同版本截图代替这项版本门禁，也不需要重拍全部同源主窗口页面。
3. 将解锁后的观察和任何必要数据变化补入报告；现有数据保持结果已经完成，只有后续操作发生新的修改时才重查对应项。可选隔离清理维持保留，不重试被 Hook 拒绝的删除。

最终构建、核心回归及发布检查没有失败记录；最终系统页版本截图、长文手动滚动和 Tab 焦点完整证据明确受锁屏阻塞。临时清理拒绝已按真实原因记录，不影响新包安装，但不能把剩余 UI 门禁写成完成。
