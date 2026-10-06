# 设置控件样式验证报告

## 结果与环境

2026-10-06，macOS 27.0.1 arm64；最终版本 **0.1.47 (48)** 已用稳定身份 VoiceInput Local Code Signing 构建、打包、安装。普通运行的 `/Applications/VoiceInput.app` 系统页已确认版本。当前分支 `codex/fix-compact-settings-controls` 从更新后的 origin/main 建立后，快进到已安装 cb93986 UI 基线。

本次仅调整设置页控件：灰底普通按钮、浅红底红字移除按钮、34×20 开关（16 圆点、28 高点击区域），行内控件居中并保持右缘。按钮和 Toggle 的原始绑定、标签及确认弹窗保留。开关显式进入 Tab 导航，支持空格；不依赖用户开启全控件键盘导航。

外部依赖及预先确认的隔离边界见 [test.md](test.md)。QA 使用 VoiceInputQA.CompactControls.20261006、Foundation 临时目录内独立模型/历史/统计路径，全部参数保存在 evidence/qa-launch-args.json。只使用非秘密演示值和 example.invalid 地址，不执行 API 调用。启动仍只读真实登录项/权限状态，测试中未点击这些写入动作。正式数据只比较 SHA-256，不输出正文。

## 用例与结果

| 用例 | 输入及预期 | 最终实际输出、约束 | 耗时 / 状态 |
|---|---|---|---|
| UI-1 样式与移除取消 | 浅色模型页；点击移除后取消，灰/红区分，配置不变 | 普通按钮浅灰、移除浅红红字；原生确认框仍有取消和移除；取消后 QA JSON hash 不变，保存状态保留；最终构建复测通过 | 首轮 23 秒；最终复核并入 UI-3 的 26 秒 / 通过 |
| UI-2 开关与键盘 | 鼠标切换；Tab 到开关，Space 每次一次 | 最终 AX 显示单一“开关按钮”、名称和 on/off；Tab 出现可见焦点环，Space on→off→on；无重复切换 | 21 秒 / 通过 |
| UI-3 绑定与持久化 | 语法校验、完成提示音、完整历史开启，退出重启；普通按钮重置/撤销 | 三个 QA 偏好均为 true，重启三个页面都显示 on；仅 QA 草稿编辑后重置/撤销恢复对应内容；最后重置为默认且保存重新禁用，没有保存演示草稿 | 重启前 26 秒，重启检查与 UI-4 共 12 秒 / 通过 |
| UI-4 深色与禁用态 | 深色模型/输入页 | 普通按钮深灰，移除按钮暗红底红字；蓝色开关与白圆点可辨；禁用保存/重置按钮变淡且 AX 标记 disabled；Picker 保持菜单样式，获取 Key 链接继承中性按钮外形且 AX 仍为 link | 与重启检查共 12 秒 / 通过 |
| UI-5 普通安装版 | 退出 QA 后无参数打开系统页 | 0.1.47 (48)，原主题浅色、登录项仍 on；普通进程无 QA 参数 | 1 秒 / 通过 |
| DATA-1 真实数据 | 前后比较偏好/模型配置/历史/统计散列 | 所有偏好键和三个数据文件 hash 均不变；Spotlight 只找到 /Applications/VoiceInput.app | 见 final-state-checks.json / 通过 |
| UT-1 核心与结构检查 | 本轮最新源码 | 核心 335 通过、0 失败；既有设置结构与签名策略检查通过 | 见下表 / 退出 0 |
| REL-1 发布 | 最新构建、ZIP、独立解包与安装 | 三份版本均为 0.1.47 (48)；稳定签名、ZIP 完整性和三份主二进制 hash 一致 | 见下表 / 退出 0 |

## 真实窗口证据

UI-1：最终安装构建，浅色模型页，普通按钮/移除按钮/禁用保存按钮和小开关；两个安全输入框均为隔离演示值。

![UI-1 - 浅色模型页按钮与开关](evidence/final-light-models.jpg)

UI-1：最终构建点击移除，只检查弹窗并取消。

![UI-1 - 移除确认与取消](evidence/final-remove-confirmation.jpg)

UI-2：最终构建 Tab 到输入完成提示音开关，有可见焦点环；后续 Space off/on 的实际状态见 final-tab-space-ax.txt 与 final-keyboard-on-ax.txt。

![UI-2 - Tab 键盘焦点环](evidence/final-tab.jpg)

UI-4：最终构建重启后，深色模型页的颜色层次及语法校验 on。

![UI-4 - 深色模型按钮与开关](evidence/dark-models.jpg)

UI-4：深色输入页，重启后完成提示音保持 on。

![UI-3 UI-4 - 深色输入页与持久化](evidence/dark-input.jpg)

UI-5：退出 QA 后的正式系统页，0.1.47 (48)，原主题与登录项状态保持。

![UI-5 - 正式安装系统页版本](evidence/normal-system.jpg)

## 构建与发布命令

所有命令在当前 worktree 执行；真实 UI 通过 Computer Use 操作 `/Applications/VoiceInput.app`。无录音、无模型调用、无登录项写入。

| 检查 | 命令 | 秒 | 退出 |
|---|---|---:|---:|
| core | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 0.59 | 0 |
| concise-settings | `zsh mac-app/scripts/test-concise-settings.sh` | 0.02 | 0 |
| signing-policy | `zsh mac-app/scripts/test-signing-policy.sh` | 0.06 | 0 |
| build | `zsh mac-app/scripts/build-app.sh` | 9.74 | 0 |
| verify-dist | `zsh mac-app/scripts/verify-release-app.sh /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app` | 0.11 | 0 |
| zip-create | `ditto -c -k --sequesterRsrc --keepParent /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.47-48.zip` | 0.07 | 0 |
| zip-integrity | `unzip -t /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.47-48.zip` | 0.02 | 0 |
| zip-unpack | `ditto -x -k /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput-0.1.47-48.zip /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-Controls-ZIP-vco58ed4.noindex` | 0.01 | 0 |
| verify-unpacked | `zsh mac-app/scripts/verify-release-app.sh /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/VoiceInput-Controls-ZIP-vco58ed4.noindex/VoiceInput.app` | 0.12 | 0 |
| stage | `ditto /Users/panghu/.codex/worktrees/mac-native-ui/voice-input/mac-app/dist/VoiceInput.app /Applications/.VoiceInput-controls-stage.app` | 0.0 | 0 |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0.11 | 0 |

最终包：`mac-app/dist/VoiceInput-0.1.47-48.zip`。dist、独立解包、安装版主二进制 SHA-256 均为：

`a80c0b4d4c65f2dd23ad27efcd0c96ac9f3079fb2d2936a04d8fc670a2853b3b`

单例 UI 分段计时见 evidence/ui-timings.json。基线采集至最终数据校验总耗时 **392.12 秒**，包含两轮焦点修正与重新构建；不把工具等待时间当成纯 UI 交互耗时。

## 本轮异常、修复及边界

- 第一候选使用 `.focusable(interactions: .activate)`，在本机默认键盘导航下 Tab/Space 不触发，UI-2 初次失败；仅在点击时请求焦点仍未解决。临时进程参数 AppleKeyboardUIMode=3 也未使该路径取得焦点，已记录对应 AX。最终改为 `.focusable(isEnabled)`，真实 Tab→焦点环→Space 切换验证通过。因而四个设置开关会进入 Tab 顺序；不声称其导航限制与原生默认完全相同。最初鼠标点击后直接 Space 的记录不能作为键盘通过证据，最终通过证据是 Tab 到达后的操作。
- 每次源码修正后重新执行核心、设置结构、签名检查和 Release；candidate-1/2 元数据仅保留追踪，结论使用最终 build-checks.json 与 release-checks.json，不沿用候选通过结果。
- 未实际启用 VoiceOver、增加对比度或减少动态效果，也未构造业务上不存在的禁用开关；相应适配为代码审查结果，不宣称实测。禁用按钮已经在真实窗口确认。
- 未执行确认删除、真实 ASR/改写服务、录音、跨应用写入、快捷键保存、登录项注册及权限修改；本轮未改这些业务。无必需 UI 用例阻塞。

## 清理与交付状态

已退出 QA 和带临时参数的测试实例，恢复无 QA 参数的普通安装版。未修改全局键盘导航或正式主题；正式偏好和数据 hash 全部不变。原安装包与候选包保留在 `.noindex` 可恢复备份，独立解包/QA 临时文件保留供追查，不进入 Spotlight。最终 Spotlight 只返回正式安装版。截图原件均保存在本变更目录并逐一检查可解码、无真实凭据。
