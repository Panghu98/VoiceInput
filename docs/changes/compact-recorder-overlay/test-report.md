# 紧凑录音浮层验证报告

2026-10-06，最终版本 **0.1.44 (45)** 已构建、签名、打包并安装。核心测试 335 项通过；正式安装的 8 个浮层检查点通过外观与可见卡片尺寸检查；普通启动的系统页显示 0.1.44 (45)。**手动横向回看的交互验收仍阻塞**，Computer Use 对浮层的滚动操作返回 `noWindowsAvailable`。该限制不影响已经观察到的单行末尾显示，但不能据此宣称完整滚动交互已通过。

本报告采用本轮最终 `build-checks.json`、`release-checks.json`、`ui-results.jsonl` 与 `ui-*.jpg`。`preliminary-*` 仅保留前期过程，不能替代最终构建或截图。新要求覆盖上一轮所有状态同尺寸的约定。

## 环境、依赖与数据边界

| 项目 | 本轮状态 |
|---|---|
| 时间与平台 | 2026-10-06，Asia/Shanghai；macOS 27.0.1，arm64；最终状态核验于 11:27:47 CST |
| 工作区 | `/Users/panghu/.codex/worktrees/mac-native-ui/voice-input` |
| 实际运行应用 | `/Applications/VoiceInput.app`，0.1.44 (45) |
| 最终主二进制 SHA-256 | `83ee52c5f7c7fccdeb0cdc9847bc3a9bcd2dbdf0df115a23796f17bd7f349f53` |
| SwiftUI / AppKit / WindowServer | 在真实安装应用上由 Computer Use 读取窗口、操作并截图；Mac 已解锁 |
| 签名 | 使用既有稳定身份 `VoiceInput Local Code Signing`；安装、dist、独立解包应用均通过发布验证 |
| QA 偏好 | 独立 suite `VoiceInputQA.CompactOverlay.20261006` |
| QA 数据目录 | `/var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-CompactOverlay-psqhtcu9.noindex` |
| QA 文件与参数 | `--qa-model-config` 指向 `model-config.json`，`--qa-history-file` 指向 `history.json`，`--qa-statistics-file` 指向 `statistics.json`；均为隔离目录下的展示数据 |
| 账号、权限与环境变量 | 无新增账号、密钥或环境变量；沿用既有 Computer Use 权限及本机签名钥匙串；未读取私钥 |
| 外部服务 | 本轮不发起云端 ASR / 模型请求，不采集真实语音，不执行跨应用插入；没有以 fixture 代替真实服务验收 |
| 敏感数据 | 截图仅包含固定测试文字、状态提示及系统页；配置、历史、统计的正式数据仅核验散列，不输出内容 |

环境与隔离基线见 [qa-environment.json](evidence/qa-environment.json)，最终状态见 [final-state-checks.json](evidence/final-state-checks.json)。浮层 fixture 在启动时只赋值一次，其证据范围是实际窗口渲染与可见内容，不能证明持续文本追加、真实 ASR、麦克风重连或重试业务成功。

## 需求与用例结果

`capture_seconds` 是从启动 fixture 到取得截图的时间，包含工具调度与等待，不是应用启动、转写或动画的性能指标。表中的“未记录”表示没有单独计时证据，不以估计值补齐。

| 用例 / 需求 | 输入与操作 | 预期及约束 | 实际结果 | 状态 | 耗时 |
|---|---|---|---|---|---|
| UT-1 / REQ-1…3 | 最终源码核心回归、设置文案与签名策略检查 | 既有核心用例与约束不回归 | 核心 335 通过、0 失败；两项脚本检查通过 | 通过 | 0.62 s |
| UI-1 短文 / REQ-1 | 正式安装 `recording`，固定文本“测试文字只占一行。” | 288×80 pt；单行；短文从左侧显示 | 可见卡片与目标尺寸一致，短文完整，文字图标无可见错位或裁切 | 外观通过 | 5.93 s |
| UI-1 长文 / REQ-1 | 正式安装 `recording`，一次注入超过一屏的固定长文；开头含 1234，末尾含 9876 | 保持 288×80 pt；单行，最新尾部可见 | 截图显示“最新尾部9876。”，未换行，卡片未纵向增长 | 末尾与外观通过 | 9.01 s |
| UI-1 准备 / REQ-1 | 正式安装 `starting` | 准备态与监听态同为 288×80 pt | “正在准备”和准备提示可见，取消入口可见，尺寸一致 | 外观通过 | 5.11 s |
| UI-1 手动回看 / REQ-1 | 前期安装阶段先后尝试坐标滚动、读取新 AX 后指定目标滚动、Raise 后再滚动 | 回看开头 1234，再回到末尾 9876；手动回看时不被自动跟随抢走 | 三次均在工具边界返回 `Computer Use server error -10005: noWindowsAvailable`；同一浮层仍可读取 AX 和截图 | 阻塞 | 未单独记录 |
| UI-1 会话跟随 / REQ-1 | 静态审查横轴跟随、手动回看门禁和新会话重置 | 当前录音不逐文本重建；下一会话恢复跟随 | `.id(state == .starting \|\| state == .recording)` 在准备与录音间保持身份，进入反馈后改变，下一会话重置；文本本身不参与身份 | 静态检查通过；动态交互未验证 | 未单独记录 |
| UI-2 处理 / REQ-2 | 正式安装 `processing` | 136×44 pt 小胶囊，图标与标题对齐 | 三点指示与“正在处理”可见；尺寸符合目标 | 外观通过；动画时序未验证 | 5.91 s |
| UI-2 完成 / REQ-2 | 正式安装 `completed` | 136×44 pt 小胶囊，完成图标与标题对齐 | 完整勾选与“输入完成”可见；尺寸符合目标 | 外观通过；动画和声音时序未验证 | 5.18 s |
| UI-2 取消 / REQ-2 | 正式安装 `cancelled` | 136×44 pt 小胶囊 | 取消图标与“已取消”可见；尺寸符合目标 | 外观通过 | 5.81 s |
| UI-2 Esc / REQ-2 | 短文监听状态按 Esc，再读取窗口 AX | 浮层收起 | AX 仅剩主窗口，见 `ui-escape.txt`；未把此结果扩展为每个反馈状态均独立测试 | 通过 | 未单独记录 |
| UI-3 警告 / REQ-3 | 正式安装 `blocked` | 288×44 pt 单行提示，保留完整原因帮助信息 | 警告单行可见，尺寸符合目标；源码保留 help / AX 全文 | 外观及静态保留检查通过；提示交互未验证 | 4.99 s |
| UI-3 麦克风 / REQ-3 | 正式安装 `microphoneUnavailable` | 288×44 pt 单行，保留重试入口 | “无法连接麦克风”与重试按钮可见且对齐；源码保留完整帮助与无障碍信息 | 外观及静态保留检查通过；真实重试未验证 | 6.13 s |
| UI-3 版本 / REQ-4 | 退出 QA 后普通启动正式安装，打开设置 → 系统 | 只读版本 0.1.44 (45)，无 QA 启动参数 | 截图及 AX 分别确认版本和构建号；最终进程 PID 85131 无 QA flags | 通过 | 未单独记录 |
| REL-1 / REQ-4 | Release 构建、发布验证、ZIP 完整性及独立解包、正式安装 | 稳定签名，版本与 ZIP 名称一致，三个主二进制相同 | 全部命令退出 0；dist、ZIP 解包、安装版 SHA-256 一致 | 通过 | 9.32 s，含构建 |

UI-1 整体为部分通过，手动回看仍阻塞。UI-2 和 UI-3 的已验收范围为表中实际观察项；静态图片不证明连续状态转换、动画时序或恢复业务成功。手动粘贴等其他详细反馈未逐一截图验收。

## 构建、核心测试与发布记录

下列命令均在上述工作区执行。原始命令数组、退出码和计时见 [build-checks.json](evidence/build-checks.json) 与 [release-checks.json](evidence/release-checks.json)。

| 检查 | 命令 | 退出码 | 秒 |
|---|---|---|---|
| UT-1 核心回归 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 0 | 0.55 |
| UT-1 设置文案与结构 | `zsh mac-app/scripts/test-concise-settings.sh` | 0 | 0.02 |
| UT-1 签名策略 | `zsh mac-app/scripts/test-signing-policy.sh` | 0 | 0.05 |
| REL-1 Release 构建 | `zsh mac-app/scripts/build-app.sh` | 0 | 8.93 |
| REL-1 dist 验证 | `zsh mac-app/scripts/verify-release-app.sh /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app` | 0 | 0.10 |
| REL-1 ZIP 生成 | `ditto -c -k --sequesterRsrc --keepParent /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.44-45.zip` | 0 | 0.07 |
| REL-1 ZIP 完整性 | `unzip -t /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.44-45.zip` | 0 | 0.02 |
| REL-1 独立解包 | `ditto -x -k /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.44-45.zip /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-CompactFinal-q_cf01ew.noindex` | 0 | 0.01 |
| REL-1 解包应用验证 | `zsh mac-app/scripts/verify-release-app.sh /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-CompactFinal-q_cf01ew.noindex/VoiceInput.app` | 0 | 0.09 |
| REL-1 安装暂存 | `ditto /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app /Applications/.VoiceInput-compact-stage.app` | 0 | 0.00 |
| REL-1 正式安装验证 | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0 | 0.10 |

核心与构建计时合计 **9.55 s**，发布命令计时合计 **0.39 s**，两者合计 **9.94 s**。8 次 fixture 启动至截图计时合计 **48.07 s**。全部已记录计时相加为 **58.01 s**，不代表任务端到端墙钟时间，也未计入普通版本页操作、Esc、人工审查、前期滚动失败和工具间等待。暂存命令的 `0.00 s` 是记录精度下的舍入值。

[core.log](evidence/core.log) 记录“335 通过，0 失败”。[concise-settings.log](evidence/concise-settings.log) 记录文案与结构约束通过，明确不替代真实 UI。[signing-policy.log](evidence/signing-policy.log) 记录签名策略检查通过。[verify-installed.log](evidence/verify-installed.log) 确认版本元数据、资源、稳定签名与 `Info.plist` 有效。ZIP 检查见 [zip-integrity.log](evidence/zip-integrity.log)。

| 交付项 | 路径 / 核验 |
|---|---|
| Release 应用 | `/Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app` |
| ZIP | `/Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.44-45.zip` |
| 独立解包 | `/var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-CompactFinal-q_cf01ew.noindex/VoiceInput.app` |
| 正式安装 | `/Applications/VoiceInput.app` |
| 三处主二进制 SHA-256 | 均为 `83ee52c5f7c7fccdeb0cdc9847bc3a9bcd2dbdf0df115a23796f17bd7f349f53` |
| 版本一致性 | dist / 解包 / 安装发布验证均通过，ZIP 名为 `VoiceInput-0.1.44-45.zip`；最终普通启动系统页显示 0.1.44 (45) |

## 实际 UI 操作与截图

8 次浮层启动均使用正式安装应用和独立 QA 参数，`open` 的退出码均为 0。以下是短文检查的完整命令；其余状态与长文的完整命令及固定输入保存在 [ui-results.jsonl](evidence/ui-results.jsonl)。`open` 返回 0 只确认启动请求完成，视觉结论来自后续 Computer Use 截图。

```sh
open -n /Applications/VoiceInput.app --args --qa-defaults-suite VoiceInputQA.CompactOverlay.20261006 --qa-model-config /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-CompactOverlay-psqhtcu9.noindex/model-config.json --qa-history-file /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-CompactOverlay-psqhtcu9.noindex/history.json --qa-statistics-file /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-CompactOverlay-psqhtcu9.noindex/statistics.json --waveform-preview --qa-recorder-state recording --qa-live-transcript '测试文字只占一行。'
```

每个状态启动后，Computer Use 实际读取并捕获浮层。普通系统页通过退出 QA、正常启动 `/Applications/VoiceInput.app` 后选择“系统”取得。以下 9 张均为最终安装构建的真实截图，已逐张检查可渲染，未包含真实转写、历史内容或凭据。

UI-1 长文。末尾“最新尾部9876。”出现在同一行，外层卡片保持监听尺寸。它证明一次赋值后的尾端定位，未证明真实文本连续追加。

![UI-1 - 长文单行与末尾9876](evidence/ui-1-long-tail.jpg)

UI-1 短文。文字从左侧开始，同一监听卡片内无换行或可见裁切。

![UI-1 - 短文单行](evidence/ui-1-short.jpg)

UI-1 准备态。准备提示与取消入口可见，卡片与监听态同尺寸。

![UI-1 - 准备态](evidence/ui-1-starting.jpg)

UI-2 处理中。小胶囊内显示三点与“正在处理”。静止截图不证明三点动画节奏。

![UI-2 - 处理小胶囊](evidence/ui-2-processing.jpg)

UI-2 完成态。勾选图标完整，标题与图标垂直位置协调。未据此判断描边动画和完成声音的时机。

![UI-2 - 完成小胶囊](evidence/ui-2-completed.jpg)

UI-2 取消态。取消图标和文字处于同一个小胶囊内。

![UI-2 - 取消小胶囊](evidence/ui-2-cancelled.jpg)

UI-3 普通警告。提示压成单行，无额外说明段落。完整 help / AX 信息的保留结论来自静态审查。

![UI-3 - 单行警告](evidence/ui-3-warning.jpg)

UI-3 麦克风异常。重试按钮可见，与图标、标题对齐。fixture 不执行真实麦克风恢复。

![UI-3 - 麦克风提示与重试入口](evidence/ui-3-microphone.jpg)

UI-3 最终普通启动系统页。版本显示 0.1.44 (45)，AX 记录为“应用版本 0.1.44，构建 45”，见 [installed-version-ui.txt](evidence/installed-version-ui.txt)。

![UI-3 - 正式安装普通启动版本页](evidence/ui-3-installed-version.jpg)

Esc 的后置观察见 [ui-escape.txt](evidence/ui-escape.txt)。它记录短文监听状态按 Esc 后仅剩主窗口，未包含浮层节点。

## 尺寸与静态检查边界

[geometry-review.json](evidence/geometry-review.json) 对 8 张浮层图进行了像素测量和逐张视觉检查。8 张截图均为 **656×304 px**，这是截图画布大小。验收对象是画布内的可见卡片，不能把画布尺寸当成 NSPanel 实测 frame。

| 状态 | 目标卡片尺寸 | 2× 下目标像素 | 实测可见卡片像素 | 结果 |
|---|---|---|---|---|
| 监听长文、短文、准备 | 288×80 pt | 576×160 px | 578×162 px | 各边误差 1 px，通过 |
| 处理、完成、取消 | 136×44 pt | 272×88 px | 274×90 px | 各边误差 1 px，通过 |
| 普通警告 | 288×44 pt | 576×88 px | 576×88 px | 通过 |
| 麦克风异常 | 288×44 pt | 576×88 px | 578×90 px | 各边误差 1 px，通过 |

测量包含材质描边和 JPEG 抗锯齿，采用每边 ±2 px 容差。所有卡片的水平中心均为 x=328 px；圆角完整，无可见图标、文本或控件被裁切。文字基线与图标对齐属于逐图视觉观察，未进行字体基线数值测量；透明窗口边距与实际 NSPanel frame 未作为通过项。

源码审查确认使用水平滚动轴和右端锚点，文本换行转为空格，并保留用户离开尾部后的跟随门禁。前期审查发现新会话可能继承上次手动回看状态，最终构建已通过监听阶段布尔 `.id` 修复。准备转录音时身份不变，进入反馈阶段后重置，下一次监听重新跟随；新增文本不会逐次重建视图。这是静态检查结论，仍需真实手动回看与连续追加测试。

完成态回调在完成呈现开始后触发，原有完成声音门禁继续防止重复；减少动态效果分支直接达到终态。代码检查未发现回归，静止截图不能验证完整动画过程、减少动态效果切换、声音输出或回调实际时间。普通警告保留完整 help 与 AX hint，麦克风提示保留重试入口、帮助和无障碍信息；悬停与 VoiceOver 朗读未实际验收。

## 异常、清理与未覆盖项

手动横向回看阻塞发生在前期安装验收。三种 Computer Use 滚动尝试均返回 `Computer Use server error -10005: noWindowsAvailable`，但 `getAXState` 和 `getScreenshot` 正常，Mac 已解锁。该失败属于当前工具无法操作浮层的边界，不能归因为锁屏或推断产品滚动实现失败。没有改用其他输入注入方式规避此限制，详细记录见 [manual-scroll-limit.txt](evidence/manual-scroll-limit.txt)。最终构建重新取得了尾标记和尺寸截图，但没有把它们当成手动回看通过。

最终状态检查确认以下结果。

- QA 进程已退出，正常安装进程 PID 85131 运行，无 QA 参数。
- 基线记录的 19 项正式偏好散列均未变化；正式 `model-config.json`、`daily-character-statistics.json`、`input-history.json` 均存在且散列未变化。此结果只覆盖被跟踪的项目，不推断其他未测文件。
- Spotlight 查询退出码 0，结果仅为 `/Applications/VoiceInput.app`。
- 隔离 QA 数据、偏好 suite、解包目录和可恢复签名备份保留；未声称已删除。沿用前轮清理被安全 Hook 拒绝后的保留规则，本轮未重试删除。
- 本轮签名备份位于 `/Users/panghu/Library/Caches/VoiceInput/release-backups/0.1.44-45-before-scroll-reset.noindex/VoiceInput.app`。保留的隔离临时目录和备份使用 `.noindex`，不影响正式应用启动。

剩余验收为手动横向回看、回到尾部、回看期间连续新增文本不抢位置，以及下一次录音重新跟随。恢复条件是用户直接用触控板/鼠标完成手势，或 Computer Use 能操作该浮层后重测，并补充相应截图和操作记录。真实 ASR、麦克风断开后重试、跨应用写入、VoiceOver 全文、逐态动画时序及减少动态效果未在本轮执行，不计入通过项。

本轮已修复静态审查发现的跨会话跟随状态问题，并用最终构建重做核心、发布和截图验证。当前交付包含新安装包和上述可核查证据；手动回看用例保持阻塞，待恢复操作能力后补齐。
