# Typeless / VoiceInput AirPods 首字诊断报告

调查开始于 2026-10-23，整理完成于 2026-10-24，时区 Asia/Shanghai。

## 结论

已完成 REA 静态分析、实际听写入口追踪、当前音频设备枚举及既有 VoiceInput 日志核对。尚未完成同步开口的 AirPods 对照，不能把约 1 秒体验差距归因到某一项实现。

最有价值的线索是 Typeless 复用音频处理对象、尝试分离采集输出与提示音播放；VoiceInput 每次重建 AVAudioEngine。VoiceInput 最近七次采集首 PCM 为 81–204 ms，首 PCM 同时立即交给识别队列。四次有音量过阈值事件的记录为 1574–1764 ms。后者只是 RMS > 0.001，不是精确语音起点，也不能证明此前整个时段都是数字零。

用户最终描述为 Typeless 约 1 秒、VoiceInput 约 2 秒。未继续采用最初“即时不丢字”的表述。

## 环境与配置

- Mac mini；系统枚举仅一个输入端点，为 AirPods 蓝牙输入，24 kHz、单声道。默认输出为 AirPods，48 kHz、双声道。没有内置麦克风。
- Typeless 2.8.3 (2.8.3.132)；VoiceInput 0.1.57 (57)。两应用原本均在运行，本次没有启动、重启或操作它们。
- VoiceInput 偏好确认 Command + =，toggle 模式；麦克风自动跟随系统默认输入。该键走 Carbon RegisterEventHotKey，不经过 Fn 专用监听。
- Typeless 麦克风偏好为空，使用默认设备；dynamicMicrophoneDegradationEnabled=true，preferredBuiltInMicId=null。代码虽支持在适用 MacBook 上选内置麦，本机此时不满足条件。尚未观测 Typeless 录音当下的实际 track settings。
- 依赖与数据边界见 test.md。未读取账号凭据、历史转写正文、音频或云端请求正文。无新云端调用、无新增录音，无测试数据需要从服务端清理。
- 安装版 VoiceInput 与 `/Users/panghu/work/voice-input-fix-hyperx/mac-app/dist/VoiceInput.app/Contents/MacOS/VoiceInput` 主二进制哈希相同：`d1f4df3afa44cdfabcd44dd2c5bcf4e9719d60f077430ec1cc098badb861e37c`。分析该工作区当前源码；未重新构建证明源码可复现，不能只用它的 Git HEAD 代表 0.1.57。

## 用例与执行结果

|用例|输入与预期|实际结果|耗时 / 退出状态|
|---|---|---|---|
|S1 初次完整性检查|REA 6.7.0 读取安装 ASAR，验证元数据|遇到未打包 native addon 与 ASAR 声明哈希矛盾，停止；保留错误|失败，exit 1；未单独精确计时|
|S1 共享录音器|明确使用 record-and-continue，保留矛盾，选择 5 个文件|4 个 JS 解析完成、0 解析失败、111803 AST 节点；语义图部分覆盖、达到节点保留上限|exit 0；输出文件从创建至最后写入约 118.50 s，包含前次失败及重试间隔，不视为纯分析耗时|
|S1 实际听写入口|补选 floating-bar.html、juYOhWy9.mjs、BUWw_RCU.mjs、package.json|2 个 JS 解析完成、0 解析失败、40971 AST 节点；仍属部分应用覆盖|exit 0；输出文件创建至最后写入约 21.48 s|
|S2 代码语义|录音生命周期、处理图、缓存、提示音、调用入口|已定位实际听写使用 Pf 类；普通停止关闭 tracks；复用 Context / Worklet；无触发前预录|通过静态检查；未单独计时|
|S2 原始字节验证|选择的 8 个文件对照 ASAR 声明 SHA-256|8/8 声明哈希及提取哈希一致|通过；脚本 exit 0|
|S3 安装与源码|版本、主二进制哈希、快捷键和音频路径|安装与 dist 哈希一致；Command + = 生效；已含 HyperX 聚合路由修复|通过只读检查；未重新构建|
|S4 现有日志|2026-10-23 23:36–23:46 的白名单时序|7 次首 PCM，4 次首信号；24 kHz/mono/480 帧，即 20 ms 硬件块；worker 调度 0.25–1.83 ms|读取通过，exit 0；不是本轮受控录音|
|M1 系统枚举|当前默认输入输出、输入种类、应用麦克风偏好|AirPods 是唯一系统输入；Typeless 内置麦替代分支不适用于当前设备|枚举通过；system_profiler 约 0.09 s；clamshell 属性查询无匹配，exit 1，Mac mini 无需该属性|
|L1 同设备冷/热启动对照|固定空闲间隔、同一耳机，观察两应用首样本与真实开口时间|未执行。需要用户操作前台并约定固定非敏感语句；Typeless 本地对齐时序采集方案也未建立|阻塞 / 待验收，无退出码|
|L2 首字端到端识别|用户指定语句、确定两应用账号/服务配置，检查首字|未执行，云端测试配置尚未确认|阻塞 / 待验收，无退出码|

本次是静态分析与被动元数据观察，没有声称通过新的录音集成测试。未记录统一墙钟起点，因此不提供伪精确的总耗时。可计量阶段见上表。

## 关键证据

1. `evidence/typeless-audio-findings.json` 保留原文件名、Unicode 字符偏移、短片段和解释。REA 归档识别后，由人工语义核对补全混淆属性访问，不能把所有结论都称为 REA 自动恢复的运行时调用图。
2. `evidence/rea-summary.json`、`evidence/rea-dictation-summary.json` 保留两次 Evidence ID、ASAR 哈希、源选择、覆盖限制和完整证据文件哈希。完整大体积记录在 `/tmp/typeless-rea-20261023/`，临时目录可能被系统清理。
3. `evidence/selected-source-integrity.json` 验证引用文件原始字节；REA 指出的 better-sqlite3 / koffi native companion 矛盾仍保留，不解释为已经确认的篡改，也不将 native 文件标为可信。
4. `evidence/voiceinput-timing-redacted.json` 只含时间、事件和数字；不是原始音频或转写正文。
5. `evidence/environment-redacted.json` 不包含耳机个性化名称、设备 UID、账号和密钥。

## 具体发现与限制

- Typeless 在模块加载时建立共享 16 kHz AudioContext；普通 reset 不关闭；Worklet 模块与节点按需创建后缓存。每次 startRecording 仍执行 getUserMedia，stop/reset 停止 tracks。没有依据说它在空闲时一直监听，或具有触发前缓存。
- 采集 Context 请求 setSinkId({type:'none'})，Worklet 没有输出；提示音使用独立 Howler Context。setSinkId 失败被忽略，静态代码不证明调用成功或缩短了蓝牙建链。
- 相同枚举输入输出设备时开始提示音延后 1200 ms，否则默认输出名含 AirPods 时延后 300 ms；这两个数字不是录音启动等待，不是测得优化幅度。默认 deviceId 的枚举匹配还会影响分支，不能直接断言本机执行了 1200 ms。
- 真正听写入口在按键进入 initializing 状态时已经开始录音，与其他检查并行；与 VoiceInput 的硬件/网络并行启动相似，不能把并行化独占为 Typeless 优势。
- Typeless 默认关闭 echoCancellation、noiseSuppression、autoGainControl。麦克风预览中有不同设置，不能把预览的降噪开关套到正常听写。
- 两者都缓存已经采集到的 PCM；Typeless Worklet 每 1024 样本回传，16 kHz 下约 64 ms，停止时 flush 尾块。VoiceInput 4096 帧是 ring slot 容量，不是必须等待满块。
- Typeless 的首样本延迟上报从 getUserMedia 前开始计时，并扣掉首块样本时长。它不包含全部快捷键上游时间，不能直接与 VoiceInput recording.requested 相减比较。
- 当前材料不能区分蓝牙链路初期无有效语音、实际开口稍晚、或其他系统路径差异。优先做同一耳机、同一开口基准的“真实声音开始 → 两应用第一有效采样”对照，再决定是否修改采集实现。

## 命令与已知失败

```sh
npx -y rea-agents@6.7.0 analyze-javascript-application /Applications/Typeless.app/Contents/Resources/app.asar --source-path package.json --source-path dist/renderer/static/js/1uHho0F_.js --source-path dist/renderer/static/js/C7lI2ZxR.js --source-path dist/renderer/static/js/CSQqv-L0.js --source-path dist/renderer/static/js/BiP8Ve7n.js --integrity-policy record-and-continue --format json
npx -y rea-agents@6.7.0 analyze-javascript-application /Applications/Typeless.app/Contents/Resources/app.asar --source-path package.json --source-path dist/renderer/floating-bar.html --source-path dist/renderer/static/js/juYOhWy9.mjs --source-path dist/renderer/static/js/BUWw_RCU.mjs --integrity-policy record-and-continue --format json
system_profiler SPAudioDataType -json
```

上述大体积输出实际重定向到临时目录，未完整输出到聊天。首次未带完整性继续策略的命令 exit 1。另按仓库 main 文档尝试 `inspect-analysis-view` 的 evidence-file 输入，被 6.7.0 拒绝，exit 1；该版本仅接受 retained-evidence / inline。未反复重跑；直接从完整已保存 Evidence 提取摘要，原证据未改写。

## 清理、变更与下一步

没有更改两应用、系统音频设备、全局 MCP 设置或 VoiceInput 快捷键。仅新增本调查文档与证据，REA 由版本固定的 npx 下载到 npm 缓存；无需服务端清理。未复制完整第三方程序到仓库。无功能或配置变更，故本轮不递增版本、不重新发布安装包。

同设备录音对照、用户开口时刻校准、Typeless 运行时真实采样、真实 UI 和首字识别仍待验收。没有录音 UI 截图，因为未进行 Computer Use；不得把本报告图片当作真实 UI 验收截图。

## 报告显示检查（仅报告网页）

使用独立无头浏览器后台打开本地 report.html，未操作用户浏览器或应用窗口。1440 px 与 390 px 视口均无页面横向溢出，内嵌图片加载成功，10 个证据折叠项存在；脚本 exit 0。相对证据链接存在、JSON 可解析。此检查不属于 Typeless / VoiceInput 真实界面验收。

![报告网页 - 桌面首屏](evidence/report-desktop.png)

![报告网页 - 窄屏首屏](evidence/report-mobile.png)
