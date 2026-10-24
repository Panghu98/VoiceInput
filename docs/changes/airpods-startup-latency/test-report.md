# AirPods 延迟测试报告

状态：进行中。0.1.60 已修复检测被无关窗口关闭通知提前停止，并通过实际10秒检测与离开页面停止验证。AirPods 语音启动延迟尚未完成对照验证。

## 环境与配置

2026-10-24，Mac mini / AirPods，以正式安装 0.1.57 (57) 为源基线，先后安装稳定签名 0.1.58/59。用户授权本地检测和后台 Computer Use，不保存音频、不调用云端。测试设计、需求映射与清理方式见 test.md。

## 当前结果

|用例|结果|实际与证据|
|---|---|---|
|UT-001、UT-002|通过|新诊断红绿验证及 350 项核心回归通过，详情见下|
|API-001|部分完成|自动检测已执行；持续发声启动延迟对照未完成|
|API-002|通过|Release、稳定签名、ZIP、正式安装和三份二进制一致性通过|
|UI-001|通过|用户截图及正式安装版 AX/后台截图均显示 0.1.58 (58)|

自动检测已启动真实本地采集，PCM 在内存处理后丢弃；仅提取白名单时间、格式和状态。未调整系统设备，未保存或上传音频。

## 本轮新鲜基线

|项目|退出码|耗时（秒）|证据|
|---|---:|---:|---|
|core-baseline|0|23.867|[日志](evidence/core-baseline.log)|
|routing-baseline|0|1.335|[日志](evidence/routing-baseline.log)|
|microphone-settings-baseline|0|3.912|[日志](evidence/microphone-settings-baseline.log)|
|signing-policy|0|0.058|[日志](evidence/signing-policy.log)|

核心检查 350 项通过。所有命令见 [baseline-checks.json](evidence/baseline-checks.json)。窄音频基线另见 [sink-baseline.json](evidence/sink-baseline.json)，全通过，8.591 秒。

API-003 已执行：实际默认输入可用、共 1 个输入设备、缺失设备拒绝、系统默认不变。未启动采集；退出码 0，总耗时 2.128 秒，临时测试目录已由脚本清理。证据：[数值结果](evidence/devices-live.log)、[命令与耗时](evidence/devices-live.json)。

## 新诊断的验证

UT-001 已通过红绿验证。红阶段缺少新诊断而失败；绿阶段覆盖 24 kHz 单声道 480 帧、静音后信号、转换前后同块/下一块、事件只发一次、只读诊断不改变 PCM 和尾帧标记。最终音频套件包括 sink 9/9、生命周期 21/21、PCM 8/8、蓝牙格式 6/6、capture-state 8/8、两种 ring sanitizer 各 3/3。

|证据|退出码|耗时（秒）|
|---|---:|---:|
|[sink-baseline](evidence/sink-baseline.json)|0|8.591|
|[sink-red](evidence/sink-red.json)|1|3.829|
|[sink-green](evidence/sink-green.json)|0|6.988|
|[io-metadata-typecheck](evidence/io-metadata-typecheck.json)|0|0.275|

只读复核发现并已修正 AudioComponent 可能为空的边界，以及证据脚本缺少 is_tail 白名单的问题。后者 true/false/非法值 3 项合成检查通过。真实输入尚未运行，不能从这些结果推断延迟已改善。

中间失败已保留：`io-metadata-typecheck-initial` 因 SDK 导入结果为非 Optional，直接 `if let` 无法编译；改为显式 Optional 后通过。`sink-green-initial` 的独立转换器与 bridge 对照在 48 kHz stereo 上字节不同；改为相同 bridge 路径的诊断开/关对照，仍要求严格字节一致，5 种格式通过。没有更改转换行为或放宽为近似相等。

## 0.1.58 发布与安装

|项目|退出码|耗时（秒）|
|---|---:|---:|
|[release-build](evidence/release-build.log)|0|24.951|
|[release-verify](evidence/release-verify.log)|0|0.1|
|[core-final](evidence/core-final.log)|0|0.526|
|[zip-create](evidence/zip-create.log)|0|0.074|
|[zip-integrity](evidence/zip-integrity.log)|0|0.023|
|[zip-extract](evidence/zip-extract.log)|0|0.009|
|[zip-app-verify](evidence/zip-app-verify.log)|0|0.094|
|[install-stage](evidence/install-stage.log)|0|0.005|
|[install-stage-verify](evidence/install-stage-verify.log)|0|0.105|

用户手动退出后替换正式安装包。版本与构建号为 0.1.58 (58)，ZIP 为 `VoiceInput-0.1.58-arm64-20261024.zip`。dist、ZIP 解包、安装主二进制 SHA-256 均为 `9d37da38d430d28e89a86ac09eef673d64e2100eb8174b71606d255ab09b3500`，strict 验签通过。旧包保存在 `/Applications/.VoiceInput-update-0.1.58.noindex/VoiceInput-0.1.57.app`。助手未启动或激活应用。证据：[installed-build.json](evidence/installed-build.json)。

真实设置页与用户触发采集待验收。生成的 Python 缓存清理受到本机防误删规则拦截，已保留，不影响应用或检测。

## 实际界面与首次自动检测

用户明确要求能通过 Computer Use 执行的操作不再二次确认。正式路径 `/Applications/VoiceInput.app` 的 AX 节点显示“应用版本 0.1.58，构建 58”，截图已检查可渲染且无音频/转写内容。

![UI-001 - 正式安装版系统页版本](evidence/ui-0158-version.png)

API-001 的前三轮由 Computer Use 点击实际“检测麦克风”。采集单元 subtype 为 ahal，三轮输入 IO=1、输出 IO=0。不能将输出 IO 开启作为当前差距原因。每轮约 0.7 秒已有 stopped，未出现首非零或首信号；默认10秒检测未能持续采集，现正追查。第三轮点击时间见 [UI时间标记](evidence/ui-0158-detection-click.json)，完整数值见 [本轮日志](evidence/live-0158-current.json)。这些不是有效的持续发声对照，不能宣称定位或修复 AirPods 延迟。

## 0.1.59 精确停止来源

Release 构建 9.812 秒、验证 0.112 秒、350 项核心 0.577 秒均退出 0。设置模型 25 项通过，白名单 29 项通过。ZIP 完整性、解包验证、安装验证均通过；dist/ZIP/安装 SHA-256 一致：`f5c7e02c352b9b5f8c51c8ebf519469c6220e1c21c7ea0929c84326d546a26c4`。详细命令与耗时见 [构建](evidence/release-0159-checks.json)、[打包](evidence/package-0159-checks.json)、[安装](evidence/installed-0159.json)。

![UI-001 - 0.1.59 正式安装包版本](evidence/ui-0159-version.png)

后台检测 14:08:56.571Z 创建引擎，281 ms 收到首 PCM，14:08:57.238Z 收到 `microphone.detection_stopped reason=window_close`，14:08:57.254Z 引擎停止。设置主窗口仍在，故证据指向未过滤的其他窗口关闭通知。没有首有效信号，也没有 ASR 事件。见 [原始白名单数值](evidence/live-0159-current.json)、[点击时间](evidence/ui-0159-detection-click.json)。此实验只证明检测缺陷，尚不能解释主录音启动差距。第 4 轮 0.1.58 则在约 262 ms 结束，未收到首 PCM。

## 0.1.60 修复与实际回归

已修复监听所有窗口关闭而提前结束检测的问题。只监听设置控件实际所属 NSWindow；保留离开页面停止行为。只读代码复核无阻塞问题。设置模型/窗口过滤共 31 项通过（命令5.218秒，退出0），包含nil、其他窗口、所属窗口、换窗和解绑。Release11.038秒、strict发布验证0.135秒、350项核心0.660秒，均退出0。构建、ZIP及安装细节：[构建](evidence/release-0160-checks.json)、[打包](evidence/package-0160-checks.json)、[安装](evidence/installed-0160.json)。

正式版为0.1.60 (60)，ZIP名称VoiceInput-0.1.60-arm64-20261024.zip；三份主二进制SHA-256均为 `bd920174609224b7ebfda1202023be0557c3f42f89f1d6e7d51092641acdf332`。

![UI-001 - 0.1.60 正式安装包版本](evidence/ui-0160-version.png)

首次修复后后台检测不再提前停止，实际界面显示已检测到声音。首PCM312ms；前137个原始块全零，首非零1771ms，原始信号越阈值1783ms，转换后同为1783ms。当前48kHz单声道、512帧块。采集转换没有额外约1秒排队的证据，但实际开口时间未控制，仍需持续发声验证。只读白名单：[live-0160-current.json](evidence/live-0160-current.json)。

![UI-002 - 完整检测后已检测到声音](evidence/ui-0160-detection-result.png)

测试音频仅内存处理后丢弃，日志未出现ASR事件；此日志结论不是网络抓包。旧安装包在隐藏noindex备份目录，未删除用户数据。尚未覆盖正常Command+=云端转写、原始开口到首字完整性、Typeless同条件A/B；不能宣称原延迟问题已修复。当前正在等待用户持续非敏感数字发声，以确定零数据是否出现在实际发声期间。

### API-004 / UI-002 清理与退出

第一轮实际采集10.007秒，结束原因timeout，engine_running=false。第二轮在切换“系统”页时发出page_disappear，12ms后完成引擎停止。重新进入检测页仍可用。截图与日志共同验证页面退出清理，截图本身不能证明采集停止。

![UI-002 - 离开检测页后的系统页](evidence/ui-0160-page-exit.png)

实际关闭所属主窗口后重新打开会调用应用的前台激活逻辑，为遵守用户后台要求没有执行该项。其过滤与解绑仅完成31项合成回归中的相关用例；真实主窗口关闭验收仍待完成，不以代码检查替代。持续发声、正常快捷键与Typeless同条件对照尚未完成，因此保留独立分支，不推送或创建PR。
