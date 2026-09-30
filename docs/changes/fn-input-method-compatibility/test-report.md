# Fn 切换微信输入法后失效：排查报告与修复方案

更新：2026-09-26。当前状态：**0.1.37 (38) 已正式安装并启动；安装版、dist、新解包三份主程序一致，系统页版本正确。微信输入法激活时已确认 HID 被动 Fn 监听注册成功，用户反馈实体 Fn 已收到，日志也有按下/松开事件。原生输入法对照与恢复/启动顺序等完整验收尚未完成。**

前半部分保留 2026-09-23 的历史排查与交接记录；最新结果见文末“安装完成与系统边界验证”。

## 结论

首要怀疑是微信输入法在较早的系统事件层拦截或改写 Fn，而 VoiceInput 只在后面的 AppKit 层监听。另一个明确的代码风险是漏收松开事件后，`isFunctionKeyPressed` 保持 true，后续按下会被去重逻辑忽略。

已确认微信输入法具备上述拦截能力，尚未证明本次它具体拦截了按下、松开，还是改变了事件字段。因此不能把“微信的 Fn 语音快捷键已开启”或“换成 CGEventTap 一定解决”写成事实。

## 当前环境与发布基线

- macOS：26.5.2 (25F84)。
- 正在运行：`/Applications/VoiceInput.app/Contents/MacOS/VoiceInput`，0.1.36 (37)。
- 微信输入法：`/Library/Input Methods/WeType.app`，2.2.3 (657)，进程 58345。
- 采样时输入源：`com.apple.keylayout.ABC`；`IsSecureEventInputEnabled()` 为 false。此结果不能证明切换微信后仍为 false。
- 当前主工作区的发布验证脚本仍为 0.1.17 (18)，不能当作已安装版本基线。
- 对应 0.1.36 发布工作区：`/Users/panghu/.codex/worktrees/voice-input-macos26-polish/voice-input`。该目录 dist 与安装包的主程序 SHA-256 一致：`bb98a873b899ae3471781b7882533256bcfa634754c0daf0c2e5c4e2e75eaae1`。后续修复应从最新发布基线隔离开展，避免覆盖已发布改动。

## 已取得的证据

### 1. 当前发布基线仅使用 NSEvent 监听 Fn

对应发布工作区 `mac-app/Sources/VoiceInput/GlobalHotKeyController.swift:120-147`：

- 本地与全局监听器都只订阅 `.flagsChanged`。
- 先要求 `keyCode == 63`，再根据 `.function` 标志判断按下/松开。
- `isFunctionKeyPressed` 相同则直接忽略；没有在该监听器内提供丢失松开的恢复机制。
- 普通组合键使用 Carbon `RegisterEventHotKey`，与单独 Fn 的路径不同。

两种 NSEvent 监听器组合用于覆盖本应用和其他应用，并不能让已在上游丢弃的事件重新出现。[Apple 事件监听文档](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/EventOverview/MonitoringEvents/MonitoringEvents.html)

### 2. 微信输入法确实存在上游可过滤监听器

只读 `CGGetEventTapList` 查询返回成功（状态 0），共 11 个监听器。微信的记录为：

```text
bundle=com.tencent.inputmethod.wetype
pid=58345
tap_id=1845636353
location=0        # kCGHIDEventTap
options=0        # defaultTap，可过滤
enabled=true
flagsChanged=true
keyDown=true
keyUp=true
```

这说明它在 HID 事件进入窗口服务器处监听，且可以修改或丢弃事件；并不证明每次 Fn 都被丢弃。[Apple 监听位置说明](https://developer.apple.com/documentation/coregraphics/cgeventtaplocation/cghideventtap)、[Apple 主动过滤与被动监听说明](https://developer.apple.com/documentation/coregraphics/cgeventtapoptions)

### 3. 现有日志不足以区分具体丢失位置

本轮仅抽取 `voice-input.log` 的白名单技术字段。当前日志存在 560 条 hotkey 记录，近期有 `event_received`、`action_resolved`，但现有日志不能把某次事件可靠关联到当时的输入源和低层事件，也不能看见已被监听器去重抛弃的按下。事件记录存在不能作为微信输入法兼容性通过的证据。

### 4. 微信 Fn 配置未确认

常规 plist 没有暴露可确认的 Fn 配置；未读取词库或用户数据库。尝试通过 Computer Use 查看设置窗口时失败：

```text
Computer Use server error -10005
SCStreamErrorDomain Code=-3811
音频/视频捕捉失败，无法开始流播放
```

没有截图证据；UI-01 记为阻塞，未改变微信设置。

## 推荐方案

1. **先做实体按键对照，确认丢失层。** 在同一普通文本窗口中切换原生输入源与微信，复用 Fn 自检；候选版本仅诊断 Fn 按下/松开、输入源、事件来源及监听健康状态，不记录文本和普通按键。区分完全没收到、收到但筛选掉、漏收松开后三种情况。
2. **把 Fn 主监听移到更早的被动事件层。** 优先验证 `CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .listenOnly, …)`，只监听必要的修饰键事件并统一送入现有快捷键状态机。正常运行使用一个主来源；若保留 NSEvent 作为降级，必须避免两个来源同时触发。回调只做轻量处理，业务操作异步交给主线程。
3. **补齐恢复和真实权限状态。** 处理 tap 超时停用、输入源切换、唤醒和权限变化；恢复时对齐实际 Fn 状态，必要时等到真实松开再允许下一次触发。不能只用 `.function` 全局位取代键码检查，否则 Fn 组合操作或特殊键可能误触发。区分监听创建成功与实体按键自检成功，继续复用已有自检反馈。
4. **保留明确的兼容性退路。** HID tap 创建能力受 OS 和权限影响，必须在正式签名应用中实测；Apple 文档对 HID 层仍载有 root 限制，不能把授权后必然成功当作保证，也不应为此默认引入 root helper。创建失败时给出可行动错误和普通组合键选项。更晚的 session tap 无法恢复已在 HID 层被丢弃的事件。
5. **验证事件顺序，不承诺绝对优先权。** `headInsertEventTap` 只在创建当时排在同一位置已有监听器之前；微信重启或重建监听器后可能改变顺序，必须覆盖启动顺序和输入源切换。如果无法稳定共存，优先避开微信实际占用的 Fn 功能或改用无冲突组合键，不通过不断争抢拦截顺序维持工作。

临时规避：如果微信设置确实把 Fn 分配给语音或其他功能，关闭或改绑该项后再做自检；或者将 VoiceInput 暂时改为一个经确认不冲突的普通组合键（如 Control + Option + Space，仅为候选）。这些设置尚未改动，效果尚未实测。

```mermaid
sequenceDiagram
    actor U as 用户实体 Fn
    participant T as 候选被动低层监听
    participant W as 微信输入法
    participant V as VoiceInput 状态机
    participant Q as 自检与验收
    Note over T,W: 推荐方案，尚未实施；先确认权限与监听位置
    alt 创建成功且事件能到达候选监听器
        U->>T: Fn 按下 / 松开
        T->>V: 单一来源、去重后的 Fn 状态
        T-->>W: 原事件继续传递
        V->>Q: 自检结果与接收计数
        Q->>Q: 原生与微信、启动顺序、切换、恢复均验收
    else 监听创建失败或事件仍缺失
        T->>Q: 明确权限 / 事件缺失原因
        Q-->>U: 冲突设置调整或普通组合键
    end
    opt 监听超时 / 唤醒 / 输入源切换
        T->>T: 恢复监听并对齐物理松开状态
        T->>Q: 重新做实体 Fn 自检
    end
```

## 执行结果与约束

| 用例 | 输入 / 操作 | 实际结果 | 耗时 / 退出状态 |
| --- | --- | --- | --- |
| DIAG-01 | Swift 只读调用 `CGGetEventTapList`、TIS 与 Secure Input 查询 | 获得上述真实元数据；没有创建监听、注入按键、请求权限 | 7.46 秒 / 0，含 Swift 启动与编译 |
| DIAG-02 | `shasum -a 256` 对比安装包与发布 dist；读取发布代码 | 哈希一致；确认 NSEvent 与状态去重路径 | 同批源码检查 0.39 秒 / 0；哈希未单独计时 |
| DIAG-03 / UI-01 | Computer Use 获取 WeTypeSettings | 捕捉失败；无法确认 Fn 设置 | 9.25 秒 / 工具错误，无 shell 退出码 |
| INT-01～04 | 真实键盘 A/B、候选 tap、连续按键、恢复与启动顺序 | 未执行；缺实体按键配合，候选修复尚未实现 | 不适用 |

上表已计时调用累计 17.10 秒，不包含其他搜索、阅读和工具往返；完整排查总耗时未独立记录。本轮没有应用代码、配置或发布包变更，没有录音、调用云端模型、改写权限或写入外部文本。没有测试生成的音频、正文、账号数据需要清理。设置窗口读取失败后未操作；未执行测试设置恢复动作。核心测试及打包未执行，因为本轮交付为分析方案，不能称作修复完成。

下一步验收门禁：按 [test.md](test.md) 补齐实体键盘与测试时段信息，完成 Fn A/B 证据；在最新发布基线上实施已验证的方案后，再完成全部真实兼容性和正式发布门禁。


## 本轮实施进展（后续用户已授权修复）

- 已从同步后的 origin/main 创建独立 codex/fix-fn-global-input-method 工作区。最新正式版源码另存为发布基线快照，原工作区不改动。
- Computer Use 本轮恢复可用，真实微信设置显示：Fn＋空格启动语音输入开启，单独 Fn 按住说话关闭。此前“设置未确认”的阻塞已解除，当前尚未修改绑定。

![UI-01 - 微信语音输入 Fn 绑定修改前](evidence/wetype-fn-before.png)

- 新增 UT-FN 测试先因生产状态类型尚未实现而退出 1；实现后 14 项通过，0 失败。该测试只证明边沿处理，不证明实体 Fn 或输入法兼容。
- 目标版本 0.1.37 (38)，构建与真实系统边界验证进行中；实体键盘型号已询问，等待用户配合。

- 基线完整核心测试完成：300 通过、0 失败，退出 0；首次干净构建中公共模块优化耗时较长。最终修复版完整核心回归及 Release 构建另行记录，不以基线结果替代。
- Fn 监听器的独立 Swift 编译检查通过，退出 0，43.24 秒（含临时模块构建）；临时目录自动清理。

- 最新完整核心回归 300/300、Fn 专项 14/14、稳定签名策略检查通过。最终命令与耗时写入 evidence/verification-results.json；core-final 的总耗时包含等待前一 SwiftPM 构建释放锁，不能视作测试运行本身耗时。
- 构建期间 Mac 自动锁定。Computer Use 返回：`The Mac is locked and automatic unlock could not unlock it. Ask the user to unlock the Mac manually before continuing.` 已请求用户手动解锁；不绕过锁屏，不在未确认退出旧应用时替换安装包。UI 与实体验收暂时阻塞，后台构建继续。


## 最终交接状态（2026-09-23 23:54，Asia/Shanghai）

实现已将 Fn 从 NSEvent 迁移到单一 HID 被动监听，加入真实释放状态恢复、输入源切换/唤醒重建以及设置页可用状态同步；普通组合键路径保持原设计。实际改动见 evidence/implementation.patch。

| 检查 | 命令 | 秒 | 退出状态 | 结果 |
| --- | --- | ---: | ---: | --- |
| core-final | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 511.22 | 0 | 通过 |
| fn-final | `zsh mac-app/scripts/test-function-key.sh` | 7.46 | 0 | 通过 |
| signing | `zsh mac-app/scripts/test-signing-policy.sh` | 0.55 | 0 | 通过 |
| release-build | `zsh mac-app/scripts/build-app.sh` | 460.2 | 0 | 通过 |
| release-verify | `zsh mac-app/scripts/verify-release-app.sh` | 0.83 | 0 | 通过 |
| zip | `ditto -c -k --sequesterRsrc --keepParent /Users/panghu/.codex/worktrees/voice-input-fn-global/voice-input/mac-app/dist/VoiceInput.app /Users/panghu/.codex/worktrees/voice-input-fn-global/voice-input/mac-app/dist/VoiceInput-0.1.37-38.zip` | 1.32 | 0 | 通过 |
| zip-integrity | `unzip -tq /Users/panghu/.codex/worktrees/voice-input-fn-global/voice-input/mac-app/dist/VoiceInput-0.1.37-38.zip` | 0.23 | 0 | 通过 |
| unpack | `ditto -x -k /Users/panghu/.codex/worktrees/voice-input-fn-global/voice-input/mac-app/dist/VoiceInput-0.1.37-38.zip /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-fn-release-wvynbpjq.noindex` | 0.15 | 0 | 通过 |
| unpacked-verify | `zsh mac-app/scripts/verify-release-app.sh /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-fn-release-wvynbpjq.noindex/VoiceInput.app` | 0.92 | 0 | 通过 |

以上已计时检查累计 982.88 秒。core-final 的 511.22 秒含 SwiftPM 排队，工具内部构建耗时 108.58 秒。首次基线构建另耗时 784.42 秒；这些时间不含人工阅读、窗口操作和等待解锁，完整会话总耗时未单独测量。

- 核心测试：300 通过，0 失败；Fn 专项：14 通过，0 失败。
- 正式版本和验证脚本：0.1.37 (38)，稳定签名身份 VoiceInput Local Code Signing，Apple Silicon，最低 macOS 14.0。
- ZIP：`mac-app/dist/VoiceInput-0.1.37-38.zip`，完整性及全新解包验证通过。只包含应用和资源，不包含个人配置、API Key、音频和历史；云端能力仍使用原有网络及用户配置。
- dist 与 ZIP 解包主程序 SHA-256 一致：`7c9ded8e3698b96480e170561618c64040cbd62ab60e3921a8c2985ec486e048`。
- 当前 `/Applications/VoiceInput.app` 仍为 0.1.36 (37)，SHA-256 为 `bb98a873b899ae3471781b7882533256bcfa634754c0daf0c2e5c4e2e75eaae1`。**三份一致性尚未完成，不能把 dist/解包一致当作已安装成功。**

| 需求 | 任务与用例 | 当前结果 |
| --- | --- | --- |
| R1 全局 Fn | SHARED-02、TEST-02、INT-01～03、INT-05 | 代码及编译通过；新包真实 tap 和实体 Fn 未验证 |
| R2 去重与恢复 | TEST-01、UT-FN-01～14、INT-03～04 | 14 项生产状态机测试通过；真实恢复场景未覆盖 |
| R3 权限与兼容 | SHARED-02、INT-02、INT-05 | 旧包实际监听列表已记录；新包系统边界因未安装而阻塞 |
| R4 微信退路 | UI-01、TEST-02 | 确认 Fn＋空格占用；尚未证明新方案失败，因此未调整绑定 |
| R5 正式发布 | INT-01、INT-02、RELEASE-01、UI-02 | 构建、签名、ZIP、两份哈希通过；安装、第三份哈希、系统页版本阻塞 |

最终再次读取 VoiceInput 窗口时仍返回 Mac 已锁定。已请求手动解锁；没有绕过锁屏或执行应用退出/安装操作。缺少真实键盘配合，不以自动生成事件冒充 Fn 验收。没有需要删除的音频、文本或账号数据；专项测试临时编译目录已清理，ZIP 解包验证副本保留于 release-consistency.json 所列 `.noindex` 临时目录。未提交、推送或创建 PR，因为必需实体验收未完成。

恢复步骤：用户解锁后确认旧应用空闲并正常退出，安装已校验的同一构建；运行发布脚本、第三份哈希与 `swift mac-app/scripts/inspect-function-key.swift --expect-hid`；打开真实系统页核对 0.1.37 (38) 并截图；在原生/微信输入源执行实体 Fn 对照。若微信仍冲突，按已有授权关闭或改绑微信 Fn＋空格并复测，不需要再次询问是否允许调整该绑定。


## 继续安装检查（2026-09-26）

用户已明确要求继续安装。本次重新核对 Fn 修复包与安装状态：dist 和新解包均为 0.1.37 (38)，主程序 SHA-256 为 `7c9ded8e3698b96480e170561618c64040cbd62ab60e3921a8c2985ec486e048`；安装包仍为 0.1.36 (37)。发布脚本、ZIP 完整性、新解包签名与版本校验均退出 0。耗时、命令及新解包目录见 [本次安装检查](evidence/installation-resume-2026-09-26.json)。

Computer Use 在读取已安装应用时再次返回 `The Mac is locked and automatic unlock could not unlock it.`，工具调用耗时 0.844 秒，无 shell 退出码。已请求用户手动解锁；当前无法确认旧应用是否空闲，尚未退出或替换旧应用。UI-02、INT-05 与实体 Fn 用例暂时阻塞，无截图可保存。没有录音、云端调用、权限变更或微信绑定变更；新解包副本保留用于后续三方一致性检查。等待解锁后继续安装及真实 UI 验证。


## 安装完成与系统边界验证（2026-09-26 10:42:14 +0800）

用户明确回复“已解锁”。Computer Use 确认旧应用准备就绪后发送正常退出操作；后续 AX 返回 connectionInvalid，进程检查确认旧程序已退出。校验暂存包后替换 `/Applications/VoiceInput.app`，旧包保留在可恢复的 `.noindex` 备份目录，详见 [安装记录](evidence/installation-resume-2026-09-26.json)。本次继续安装同一修复构建，未修改代码或重新构建。

环境：macOS 26.5.2，当前用户会话；沿用既有辅助功能权限，没有新权限提示或授权变更。只读查询时输入源为 `com.tencent.inputmethod.wetype.pinyin`，Secure Input 为 false。无需新增账号、环境变量或网络端点；未读取密钥、词库或用户数据库。

| 用例 / 需求 | 输入与操作 | 预期与实际输出 | 秒 / 退出状态 |
| --- | --- | --- | --- |
| RELEASE-01 / R5 | 暂存复制、版本与稳定签名校验、替换、安装版发布脚本 | 全部通过，安装版本 0.1.37 (38) | 4.305 / 0 |
| RELEASE-01 / R5 | 安装、dist 与新 ZIP 解包主程序 SHA-256 比对 | 三者一致：`7c9ded8e3698b96480e170561618c64040cbd62ab60e3921a8c2985ec486e048` | 包含于安装检查 / 0 |
| INT-05 / R1、R3 | `swift mac-app/scripts/inspect-function-key.swift --expect-hid` | VoiceInput enabled=true、location=0、listen_only=true、flags_changed=true；微信同时存在 HID 主动监听 | 7.001 / 0 |
| UI-02 / R5 | 从正式安装路径启动，打开设置 → 系统 | 显示 0.1.37 (38)，与 Info.plist、验证脚本、ZIP 名称一致 | 2.029 / Computer Use 成功 |
| UI-02 / R1、R3 | 打开设置 → 录音与输入 | 快捷键 Fn；状态 Fn 监听已注册；测试入口可见 | 1.561 / Computer Use 成功 |
| INT-01 微信部分 / R1 | 请求用户在当前微信输入法下点击测试并按实体 Fn | 用户明确反馈“显示已收到 Fn 或测试成功”；白名单日志有实体按下和松开事件 | 用户操作未独立计时 / 用户反馈通过 |
| INT-01 原生部分、INT-03～04 / R1～R4 | 原生 A/B、连续按键、启动顺序及恢复 | 原生及切回微信已请求用户执行；其余未完成 | 待验证 |

![UI-02 - 正式安装包系统页版本 0.1.37 (38)](evidence/installed-system-0.1.37-38.jpg)

![UI-02 - 正式安装包 Fn 监听已注册及测试入口](evidence/installed-input-fn-listener.jpg)

![INT-01 - 用户反馈微信 Fn 成功后的界面状态，瞬时成功提示未捕获](evidence/wetype-after-user-self-test.jpg)

截图内容为有效 JPEG（工具返回格式），已将误用的 png 扩展名更正为 jpg，未修改图像内容。尺寸与格式检查通过，可渲染且未包含密钥、转写正文或音频。成功提示未及时捕获，回读截图仅显示监听已注册。当前白名单记录包含 pressed/released，但未见 self_test.succeeded，因此只将其作为按键已到达的支持证据，不能单凭这些日志证明点击自检的操作路径或排除用户主动录音。

版本页与 Fn 页操作截图 3.590 秒、安装过程 4.305 秒、HID 查询 7.001 秒，合计 14.896 秒；不包括其他读取、启动、人机协调和等待，完整会话总耗时未单独测量。命令级耗时见 [安装记录](evidence/installation-resume-2026-09-26.json)，系统状态见 [监听记录](evidence/installed-hid-tap-check.json)，截图元数据见 [界面记录](evidence/installed-ui-verification.json)，Fn 事件仅保留 [白名单技术字段](evidence/installed-fn-events.json)。

清理与恢复：暂存安装目录已移除，旧版本备份和 ZIP 解包副本保留用于回滚/验证。自动化没有点击开始录音、调用模型服务或修改微信设置；窗口留在 Fn 测试页供用户操作。没有新增敏感测试数据需要删除。只有实际验证仍冲突才按既有授权调整微信 Fn＋空格。未提交、推送或创建 PR，必需稳定性用例尚未完成。


## GitHub 代码同步（2026-09-30）

用户明确要求“将最新的代码同步到 GitHub”。本次按此授权同步已安装的 0.1.37 (38) 源码与验收记录到 `codex/fix-fn-global-input-method` 分支；未新增功能或修改运行行为，无需再次递增应用版本。其他工作区尚未交付的原型及设置间距候选不混入本次已安装版本。

为保持差异可审查，先单独提交已发布的 0.1.36 源码基线（`44a5e9f0be654e096fa0a7a9d55f15c9371cd18a`），其 70 份文件逐一与 source-baseline.json 的 SHA-256 核对，随后提交 0.1.37 的 Fn 修复、测试和证据。应用自带的 0.38 秒完成提示音属于构建所需资源，已纳入基线；不包含用户录音、个人配置、模型密钥或 dist 构建目录。凭据模式扫描仅命中既有脱敏测试的明确假数据，未发现真实凭据。

| 验证 | 命令 | 秒 | 退出状态 |
| --- | --- | ---: | ---: |
| sync-core | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 3.651 | 0 |
| sync-fn | `zsh mac-app/scripts/test-function-key.sh` | 1.224 | 0 |
| sync-installed-release | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0.128 | 0 |

本次核心测试 300 通过、Fn 测试 14 通过、安装版发布验证通过；上述检查总计 5.003 秒。记录见 [同步验证](evidence/github-sync-verification.json)。既有安装版主程序哈希仍为 `7c9ded8e3698b96480e170561618c64040cbd62ab60e3921a8c2985ec486e048`。

本次用户授权的是代码同步，原生输入法 A/B、唤醒与完整稳定性用例仍保持待验证；不把推送等同于全部修复验收，不创建 PR 或更新 main。未运行新的云端测试，未改变应用、微信设置或系统权限；本地测试临时目录由测试脚本清理，证据日志保留。
