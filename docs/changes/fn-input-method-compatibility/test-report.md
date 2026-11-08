# Fn 切换微信输入法后失效：排查报告与修复方案

日期：2026-09-23。结论状态：**已定位高可信机制与代码缺口；尚未取得实体 Fn 的输入源 A/B 事件证据，也未实施修复。**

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


## 后续实施记录

2026-09-26：0.1.37 (38) 修复版已正式安装并启动，发布包/新解包/安装版主程序一致，真实系统页版本和 HID 被动 Fn 监听注册均通过。用户反馈微信输入法下已收到实体 Fn，诊断元数据也包含按下和松开；原生输入法对照及完整稳定性用例仍待完成。完整记录见 [实施测试报告](/Users/panghu/.codex/worktrees/voice-input-fn-global/voice-input/docs/changes/fn-input-method-compatibility/test-report.md)。
