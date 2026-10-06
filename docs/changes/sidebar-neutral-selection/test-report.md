# 侧栏灰阶样式验证报告

2026-10-06，macOS 27.0.1 / arm64。最终正式安装版本 **0.1.46 (47)**。浅色、深色、鼠标、方向键跨分组、Tab 及隐藏后重新激活的检查均通过；正常启动已恢复。核心 335 项通过，Release、稳定签名、ZIP、安装一致性检查通过。

## 范围与环境

用户要求侧栏采用 Codex 参考图的灰色选中底和灰色图标。保留原生 List 的 selection/tag、页面导航、字号和上一轮图标左缘；只关闭当前侧栏 NSTableView 的原生高亮绘制。选中行使用系统灰阶背景，文字与图标使用系统语义颜色，适配深浅主题。

依赖与权限清单见 [test.md](test.md)。本轮使用既有 SwiftUI/AppKit/WindowServer、Computer Use 和稳定身份 VoiceInput Local Code Signing，不新增权限，不读取私钥。深色测试使用独立 suite `VoiceInputQA.NeutralSidebar.20261006` 和目录 `/var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-NeutralSidebar-20yaca6n.noindex` 下的空配置/历史/统计；完整启动参数见 [qa-launch-args.json](evidence/qa-launch-args.json)。没有真实录音、云端模型请求或跨应用输入。

工作区为 `/Users/panghu/.codex/worktrees/mac-native-ui/voice-input`，分支为 `codex/fix-sidebar-neutral-selection`；同步最新 origin/main 后快进到已安装 83fba32 UI 基线，避免回退既有功能。

## 用例与结果

| 用例 | 输入/操作 | 预期 | 实际与约束 | 结果/耗时 |
|---|---|---|---|---|
| UI-1 浅色 | 正常安装启动，选择系统；Up 两次到录音与输入；Tab | 灰底、灰色图标、选中项清晰；导航和焦点保持 | 系统→数据与隐私→录音与输入的 AX 选中态与页面一致；Tab 后选中态仍为录音与输入，无蓝色高亮 | 通过；3.89 s |
| UI-2 深色 | 正式安装的隔离 QA 深色主题；点击历史，Down 跨组到模型，Up 返回历史，再点击录音与输入 | 灰阶适配、键盘跨分组和鼠标导航正确 | 深色灰底与浅色文字清晰，灰色图标可见，AX 路径逐步吻合；仅访问空 QA 数据 | 通过；4.04 s |
| UI-2 焦点恢复 | 深色 QA Cmd+H 隐藏，再 open 同一安装应用 | 选中状态保留，不恢复蓝色高亮 | 重新显示录音与输入，灰色选中背景保留 | 通过；恢复观察 0.47 s |
| UI-3 正式恢复 | 退出 QA 后无参数正常启动，打开系统页 | 跟随系统，版本 0.1.46 (47) | 截图/AX 确认主题跟随系统、版本和构建；进程无 QA 参数 | 通过；0.75 s |
| UT-1 | 本轮核心、简洁设置、签名策略脚本 | 无回归 | 335 通过、0 失败；脚本均退出 0 | 通过；0.63 s |
| REL-1 | Release、ZIP、独立解包、安装验证 | 稳定签名，版本和 hash 一致 | 全部退出 0；dist/ZIP 解包/安装主二进制完全一致 | 通过；详细计时见下 |

UI 结果保存在 [light-navigation.json](evidence/light-navigation.json)、[dark-navigation.json](evidence/dark-navigation.json)、[ui-timings.json](evidence/ui-timings.json) 与相应 AX 文件。UI 计时是工具调用时间，包含截图与读取，非产品响应性能。已记录 UI 调用共 9.15 s，最终命令共 10.00 s；两者合计 19.15 s，不含人工审查、前两次候选试验和调用间等待。

## 真实截图

UI-1，最终浅色系统页：中性灰图标、灰色选中背景，真实版本可见。

![UI-1 - 浅色灰阶侧栏与版本](evidence/light-system.jpg)

UI-1，方向键切换到录音与输入后，原选中项恢复未选状态。

![UI-1 - 浅色键盘切换](evidence/light-input.jpg)

UI-2，隔离深色主题的同一正式安装版。

![UI-2 - 深色灰阶侧栏](evidence/dark-system.jpg)

UI-2，跨分组键盘导航后鼠标选择录音与输入，再隐藏并重新激活，选中背景仍为灰色。

![UI-2 - 深色焦点恢复](evidence/dark-focus-restored.jpg)

UI-3，退出 QA 后普通启动，主题恢复跟随系统，安装版本为 0.1.46 (47)。

![UI-3 - 正式配置恢复](evidence/normal-restored.jpg)

截图均为 Computer Use 实际捕获，文件可渲染，不含真实转写、历史正文或凭据。内容区系统开关仍使用原有蓝色，不属于本次侧栏改动。

## 像素复核

[visual-review.json](evidence/visual-review.json) 逐图检查 5 张最终截图。在侧栏导航区域 x20…434、y110…674 内，蓝色像素均为 0；改前为 28177。浅色选中底采样为 RGB 222/222/222，深色为 78/78/78。图标核心左缘为 41–42 px，文字列与改前的同阈值比较差不超过 1 px，未见布局位移。正文蓝色开关与顶部系统共享指示不在此次导航区域测量范围内。

## 构建与发布

| 检查 | 命令 | 退出码 | 秒 |
|---|---|---|---|
| core | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 0 | 0.56 |
| concise-settings | `zsh mac-app/scripts/test-concise-settings.sh` | 0 | 0.02 |
| signing-policy | `zsh mac-app/scripts/test-signing-policy.sh` | 0 | 0.05 |
| build | `zsh mac-app/scripts/build-app.sh` | 0 | 8.93 |
| verify-dist | `zsh mac-app/scripts/verify-release-app.sh /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app` | 0 | 0.12 |
| zip-create | `ditto -c -k --sequesterRsrc --keepParent /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.46-47.zip` | 0 | 0.07 |
| zip-integrity | `unzip -t /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.46-47.zip` | 0 | 0.02 |
| zip-unpack | `ditto -x -k /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.46-47.zip /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-Neutral-717rzo0q.noindex` | 0 | 0.01 |
| verify-unpacked | `zsh mac-app/scripts/verify-release-app.sh /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-Neutral-717rzo0q.noindex/VoiceInput.app` | 0 | 0.1 |
| stage | `ditto /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app /Applications/.VoiceInput-neutral-stage.app` | 0 | 0.0 |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0 | 0.12 |

完整记录见 [build-checks.json](evidence/build-checks.json)、[release-checks.json](evidence/release-checks.json)。ZIP 为 `/Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.46-47.zip`。三个主二进制 SHA-256 均为 `22fed119c083131f4ed55ab378bae299b068a580c333e7905c8f463b89138c1b`。Info.plist、验证脚本、ZIP 文件名与真实系统页均对应 0.1.46 (47)。

## 候选失败、清理与边界

候选 1 仅使用 listItemTint.monochrome，可使图标灰阶，但系统选中底仍蓝色；候选 2 增加行背景，蓝色高亮仍在灰底上方。两个候选均未当成成功交付，截图与构建/发布元数据以 candidate-1/2 前缀保留。最终通过局部 AppKit 桥接关闭该列表的高亮绘制，重新构建、签名、打包、安装并完成上述真实测试。

桥接只沿自身祖先查找 NSTableView，不扫描其他窗口，不改变代理、选中状态或键盘事件。Apple 对 [selectionHighlightStyle.none](https://developer.apple.com/documentation/appkit/nstableview/selectionhighlightstyle-swift.enum/none) 的定义用于此实现。仍依赖 SwiftUI 在 macOS 上的原生列表层级；实际运行验收覆盖本机 macOS 27.0.1，macOS 14 的 helper 类型检查通过但未运行旧系统 UI。

[final-state-checks.json](evidence/final-state-checks.json) 确认正式偏好、模型配置、历史及统计文件散列均未变化，安装 hash 与发布包一致；Spotlight 仅显示 `/Applications/VoiceInput.app`。QA 进程已退出，正式应用无参数运行。隔离 suite、.noindex 临时数据和可恢复签名备份保留，未删除用户数据。

未改变系统主题、系统辅助功能或全局强调色；未测增加对比度和非当前系统字体配置。录音业务、云端服务与上一轮浮层横向回看不在本轮变更范围，不将本轮侧栏验收扩展到这些能力。
