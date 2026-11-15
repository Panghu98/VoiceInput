# ub-mode 优化测试报告

日期：2026-11-15（北京时间）。结果：**代码优化与 0.1.81 (81) 安装已执行；完整功能验收尚未通过。** 最终后台回归 36/36 条命令退出 0，核心 594 项、Web 19 项和浏览器 10 个交互检查通过。真实安装界面与硬件用例仍阻塞；全程生产数据不变观察未通过；全仓库 ub-mode 指标没有全部达标。未推送、未创建 PR。

## 环境与基线

- 系统：macOS 27.0.1 (26A434)，arm64；Swift 6.3.3；Node v25.5.0；Python 3.12.11。详细版本见 [environment.json](evidence/environment.json)。
- 原工作区 `/Users/panghu/work/voice-input` 的 main 为 `5c7a0f5`，版本 0.1.16 (17)；同步到的 origin/main 为 `f9c689c`，版本 0.1.17 (18)。正式安装原为 0.1.80 (80)，与 compact-workbench 的 `8421761` 发布二进制一致。
- 本轮独立工作区 `/Users/panghu/work/voice-input-ub-mode`，分支 `codex/fix-ub-mode-optimization`。从已同步 main 起分支，合入已交付 0.1.80 源码与本地设计资料。没有改变原工作区或其它 worktree。
- 仅后台操作。没有关闭、激活或重新启动用户正在使用的正式应用，没有打开麦克风或播放测试音频。

## 外部依赖与配置

详细用途、数据、权限、敏感性、清理和用例映射见 [test.md](test.md)。本轮只使用当前正式配置中的 `openspeech.bytedance.com` 与 `ark.cn-beijing.volces.com`，模型分别为 `volc.seedasr.sauc.duration`、`doubao-seed-2-0-mini-260428`。Key 只在测试进程内读取。

普通改写和排版使用原工作区已忽略的 `.env.integration.local` 中 10 个现有变量：`VOICEINPUT_INTEGRATION_TEXT`、`VOICEINPUT_INTEGRATION_PROTECTED_TOKENS`、`VOICEINPUT_FORMAT_ORDERED_TEXT/TOKENS/LEAD_IN`、`VOICEINPUT_FORMAT_UNORDERED_TEXT/TOKENS/LEAD_IN`、`VOICEINPUT_FORMAT_SINGLE_TEXT/TOKENS`。变量均已配置；没有把值、密钥、音频或模型输入输出正文写入证据。

## 需求、输入与实际结果

| 用例 / 需求 | 输入与预期 | 实际结果 | 状态 |
| --- | --- | --- | --- |
| SKILL / REQ-01 | 安装指定上游 skill，留版本与哈希 | 安装到 ~/.codex/skills/ub-mode；上游 ref 与文件 SHA-256 已记录 | 通过 |
| BASELINE / REQ-02 | 对齐已安装版本，防止覆盖较新功能 | 0.1.80 实际源码作为改动基线；8 处文档合并冲突已处理 | 通过 |
| STORE / REQ-03 | 同实例 100 次并发历史写入、100 次字符统计；20 轮同时保存 ASR/LLM | 先复现 24 项失败；修复后无丢失，字段与格式保持兼容 | 通过 |
| STORE-IO / REQ-03 | 0755 目录修复、0600 文件；写入失败保留旧内容；相同 ID 重试、重复删除 | 目录0700、文件0600；失败保留哨兵且清理临时文件；重试与删除幂等 | 通过 |
| CORE / REQ-03/04 | 全部核心断言，使用合成数据与临时目录 | 最终 594 通过、0 失败；优化前 523 通过 | 通过 |
| TSAN / REQ-03 | 同一最终测试集，开启 Swift Thread Sanitizer | 594 通过，无竞争报告；24.694 秒，退出0 | 通过，限执行路径 |
| AUDIO / REQ-04 | C 环形缓冲、合成 PCM、蓝牙格式、生命周期、音频投递 | 环形缓冲 ASan/UBSan/TSan 通过；sink9、生命周期22、PCM8、蓝牙6、capture state10、投递7、波形12 通过 | 通过，未接硬件 |
| FN/MIC / REQ-04 | Fn 状态机、麦克风路由、设置生命周期、真实设备只读枚举 | Fn14、路由15、设置31；读取1个输入设备，未采音，系统默认未改变 | 通过，物理 Fn 待验收 |
| SETTINGS/WINDOW / REQ-04 | 隐藏窗口尺寸迁移、独立 pasteboard、动画时间轴 | 窗口13；独立剪贴板复制一致；录音动效31、改写动效19 | 通过，非完整原生 UI |
| CLIENT / REQ-04 | URLSession 合成响应、错误、用量回调 | 13 项通过，网络调用0；启动诊断6、发送门10 通过 | 通过，不能代替云端 |
| LIVE-CLIENT / REQ-04 | 当前正式 ASR/LLM，固定合成输入，隔离用量 | 两阶段均通过；ASR匹配=true、用量回调各1；LLM总816 tokens | 通过 |
| LIVE-ASR / REQ-04 | 同一合成音频分别640/3200字节分包 | 111/23包；字节守恒、唯一空终包、最终匹配均通过；总3256/2951ms | 通过 |
| LIVE-REWRITE / REQ-04 | 既有正文与5个保护项 | HTTP200、四字段、关闭思考、5/5保护项及顺序通过；946ms | 通过 |
| LIVE-FORMAT / REQ-04 | 有序、无序、单句三个既有 fixture | 均HTTP200；总领句、结构与保护词通过；1029/813/724ms。前两类经过生产语义保护纠正 | 通过，采用生产最终解析结果 |
| LIVE-PROMPT / REQ-04 | 脚本固定短句与自定义标点规则 | HTTP200、规则与生产解析通过；828ms | 通过 |
| LIVE-TRANSFER / REQ-03/04 | 临时保存→导出→导入→重开→真实请求 | 一致性、目录/文件权限、提示词请求与输出通过；凭据副本在请求前删除；1177ms | 通过 |
| WEB / REQ-04 | 锁定依赖构建、原有脚本、提取后的快捷键行为 | 19项通过：10项源码契约、4项路由、5项快捷键行为；生产构建成功 | 通过，源码契约不算 UI 交互 |
| WEB-UI / REQ-04 | 隐藏浏览器中的模拟录音、取消、恢复、设置、词典 | 10个检查通过；96.523秒；截图均为演示内容 | 通过，仅 Web 原型 |
| RENDER / REQ-04 | 原生离屏渲染浅/深色、空态、长内容 | 25张图片生成；系统页呈现0.1.81 (81)；无窗口、无热键、无云端 | 仅渲染检查，非安装 UI 验收 |
| RELEASE / REQ-05 | 构建、签名、打包、安装、校验 | dist、ZIP解包、安装二进制SHA-256一致；验证脚本通过；旧0.1.80负向验证按预期拒绝 | 包与磁盘安装通过 |
| DATA-OBSERVE / REQ-04 | 整轮前后生产文件字节相同 | 最终67.929秒整轮对比为false；历史、字符统计、用量在12:19:02同时更新。归因未证实，见下文 | **未通过 / 待归因** |
| UI/HARDWARE / REQ-05 | 真实安装设置版本、导航、保存重开、录音/取消/输入 | 原生后台点击、键盘及重启无法保证不抢焦点；未执行 | **阻塞** |

## 数据变化观察

安装阶段的四个生产文件前后比较为相同；两次独立客户端探针也报告其观察窗口内的生产用量未改变。这些结论只覆盖各自的时间段。

最终全量回归期间，12:19:02 的历史、字符统计和用量文件均出现更新。正式 VoiceInput 进程从前一天18:16持续运行。最新历史的原文与本轮所有云端测试 fixture 均不相同（只比较布尔值，不输出正文）。这与正常应用在后台继续使用的情况一致，但没有记录实际写入进程，因此不能证明具体来源，也不能声称整轮数据不变。没有回滚、删除或覆盖这些数据。证据见 [production-data-observation.json](evidence/production-data-observation.json)。

专项测试的保存位置均是随机临时目录；ASR探针只生成文件并发送网络请求，配置迁移探针只在临时私有目录保存。后续若需排除并行使用，应在用户自行停止输入的独立时间窗口复验，并采集只含路径/进程的写入元数据。

## 真实界面证据与边界

WEB-UI-01：在隐藏浏览器点击开始，出现录音状态和持续时间。

![WEB-UI-01 - 开始录音后的状态](evidence/web-recording.jpg)

WEB-UI-02：结束模拟录音，进入处理状态；随后产生演示历史。恢复原声、撤销确认、词典增删均通过界面树检查。

![WEB-UI-02 - 结束录音后的处理状态](evidence/web-processing.jpg)

![WEB-UI-02 - 完成后的历史结果](evidence/web-history.jpg)

WEB-UI-05/06/07：改写模型保存；录制 Control+Shift+Space、切换触发方式后提示同步；新快捷键能开始模拟录音。

![WEB-UI-06 - 自定义快捷键与触发设置](evidence/web-settings.jpg)

WEB-UI-08：按 Escape 后立即观察到“已取消 / 没有写入内容”；反馈是短暂状态，不用较晚时刻已消失的提示作失败判据。

![WEB-UI-08 - Escape 取消且不写入](evidence/web-cancelled.jpg)

原生 RENDER-SYSTEM：下图由离屏渲染入口生成，属于合成环境。它显示版本读取结果，不证明已打开正式安装窗口的设置页，也不证明当前常驻进程已切换为0.1.81。

![RENDER-SYSTEM - 离屏系统页，仅作布局与版本展示检查](evidence/native-rendered/light-settings-system.png)

共5张浏览器截图、25张原生离屏图，全部存在且可解码；见 [image-checks.json](evidence/image-checks.json)。原生真实历史页只做后台读取，未保存包含用户正文的截图。

## 计时、退出状态与命令

最终回归入口：

```sh
python3 scripts/run-regression.py --output docs/changes/ub-mode-optimization/evidence/regression-final --live-config '/Users/panghu/Library/Application Support/VoiceInput/model-config.json' --live-env /Users/panghu/work/voice-input/.env.integration.local
```

完整逐项命令与工作目录在 [commands.md](commands.md)，原始记录为 [checks.json](evidence/regression-final/checks.json)。主命令退出0，36条命令通过，墙钟67.929秒。退出0不包含额外的数据观察断言和真实 UI 门禁。

| 命令/批次 | 秒 | 退出 | 证据 |
| --- | ---: | ---: | --- |
| core | 2.657 | 0 | [日志](evidence/regression-final/core.log) |
| app-build | 0.509 | 0 | [日志](evidence/regression-final/app-build.log) |
| signing-policy | 0.077 | 0 | [日志](evidence/regression-final/signing-policy.log) |
| recorder-sink | 6.394 | 0 | [日志](evidence/regression-final/recorder-sink.log) |
| function-key | 0.945 | 0 | [日志](evidence/regression-final/function-key.log) |
| microphone-routing | 1.633 | 0 | [日志](evidence/regression-final/microphone-routing.log) |
| microphone-settings | 4.458 | 0 | [日志](evidence/regression-final/microphone-settings.log) |
| microphone-devices | 1.482 | 0 | [日志](evidence/regression-final/microphone-devices.log) |
| model-usage-clients | 1.488 | 0 | [日志](evidence/regression-final/model-usage-clients.log) |
| recorder-motion | 4.564 | 0 | [日志](evidence/regression-final/recorder-motion.log) |
| rewrite-motion | 5.055 | 0 | [日志](evidence/regression-final/rewrite-motion.log) |
| concise-settings | 0.040 | 0 | [日志](evidence/regression-final/concise-settings.log) |
| asr-startup-diagnostics | 5.799 | 0 | [日志](evidence/regression-final/asr-startup-diagnostics.log) |
| doubao-immediate-send | 1.075 | 0 | [日志](evidence/regression-final/doubao-immediate-send.log) |
| input-cancellation-source-contract | 0.041 | 0 | [日志](evidence/regression-final/input-cancellation-source-contract.log) |
| feedback-input-order-source-contract | 0.037 | 0 | [日志](evidence/regression-final/feedback-input-order-source-contract.log) |
| waveform-live-response-source-contract | 0.039 | 0 | [日志](evidence/regression-final/waveform-live-response-source-contract.log) |
| window-size-compile | 0.772 | 0 | [日志](evidence/regression-final/window-size-compile.log) |
| window-size | 0.441 | 0 | [日志](evidence/regression-final/window-size.log) |
| configuration-clipboard-compile | 0.612 | 0 | [日志](evidence/regression-final/configuration-clipboard-compile.log) |
| configuration-clipboard | 0.289 | 0 | [日志](evidence/regression-final/configuration-clipboard.log) |
| recording-audio-delivery-compile | 0.505 | 0 | [日志](evidence/regression-final/recording-audio-delivery-compile.log) |
| recording-audio-delivery | 0.345 | 0 | [日志](evidence/regression-final/recording-audio-delivery.log) |
| waveform-display-cadence-compile | 4.718 | 0 | [日志](evidence/regression-final/waveform-display-cadence-compile.log) |
| waveform-display-cadence | 0.346 | 0 | [日志](evidence/regression-final/waveform-display-cadence.log) |
| input-cancellation-compile | 0.503 | 0 | [日志](evidence/regression-final/input-cancellation-compile.log) |
| input-cancellation | 0.341 | 0 | [日志](evidence/regression-final/input-cancellation.log) |
| web-build | 1.621 | 0 | [日志](evidence/regression-final/web-build.log) |
| web-test | 0.296 | 0 | [日志](evidence/regression-final/web-test.log) |
| live-models | 4.160 | 0 | [日志](evidence/regression-final/live-models.log) |
| integration-tools-build | 3.421 | 0 | [日志](evidence/regression-final/integration-tools-build.log) |
| live-asr-streaming | 7.229 | 0 | [日志](evidence/regression-final/live-asr-streaming.log) |
| live-rewrite | 1.266 | 0 | [日志](evidence/regression-final/live-rewrite.log) |
| live-formatting | 2.618 | 0 | [日志](evidence/regression-final/live-formatting.log) |
| live-custom-prompt | 0.882 | 0 | [日志](evidence/regression-final/live-custom-prompt.log) |
| live-configuration-transfer | 1.213 | 0 | [日志](evidence/regression-final/live-configuration-transfer.log) |

其它批次：Thread Sanitizer24.694秒；浏览器交互96.523秒；发布构建/核心复验/发布验证合计12.281秒；ZIP和安装验证、注册修正合计0.465秒。最终安装包再次复核0.120秒、退出0且摘要仍一致。上述已记录批次与最终回归墙钟相加为202.012秒，包含重复的核心检查，不是整项任务耗时。离屏渲染、覆盖率及部分质量工具没有统一计时，未估算补值。细分断言的时间以日志已有记录为准，未记录的单条断言不虚构时间。

## 覆盖率与质量工具

结果与范围详见 [audit.md](audit.md)。VoiceInputCoreTests 对生产核心代码的行覆盖为83.94%，函数82.01%，region74.26%；新 PrivateFile 行覆盖100%。这些数字排除了测试文件，且不包含独立脚本、AppKit、C或真实 UI 的合并覆盖。Fn和RewriteFeedbackMotion在这份覆盖数据中为0，是因为对应测试通过独立程序运行，不能把两者相加后声称已得到全仓库覆盖率。

快捷键5个行为测试覆盖100%，CRAP为9和1。6个突变杀死5个，1个等价候选存活，原始83.3%，退出3。支持语言的重复候选扫描未发现相似度≥0.8的候选。旧原型仍有7个函数复杂度>10，最高82；全量突变扫描也有未覆盖位置。官方工具不支持Swift，**不宣称全仓库CRAP、重复或突变门槛已通过**。

## 首次失败、修正与未通过项

1. 新测试起初尝试 Swift Testing，当前工具链报缺少Testing模块，17.570秒、退出1。改用项目已有测试执行器；该失败不算行为缺陷复现。
2. 真正的修复前回归为568通过/24失败，10.938秒、退出1，证实并发更新丢失及目录权限问题。修复后592通过，13.892秒、退出0；补充原子替换失败保留旧文件的用例后，最终594通过。
3. 首轮统一回归29条命令中28通过，波形独立编译遗漏WaveformSensitivity依赖，退出1；补齐核心源码编译依赖后，针对性复验编译/运行均退出0。最终完整运行36/36通过。
4. 安装后LaunchServices注册首次路径缺少一层Frameworks，退出127；使用系统实际路径后退出0，0.021秒。
5. 自动审批检查拒绝了含暂存目录递归清理的安装命令；该命令未执行。后续取消清理步骤并完成安装，保留空暂存目录，没有通过其它途径删除它。
6. 最终整轮生产数据不变断言为false，按待归因保留；全量质量门槛、原生 UI / 硬件验收和缺少fixture的专项仍未通过或未执行。

## 发布、清理与后续

- 安装：`/Applications/VoiceInput.app`，磁盘版本0.1.81 (81)。ZIP：`mac-app/dist/VoiceInput-0.1.81-81-macOS.zip`。
- 三份主二进制 SHA-256：`5543e898c45d660f4e12cecbc09d25c354762903f02d5185c26c0a08446075bd`。ZIP完整性、签名、资源与版本验证通过；负向检查正确拒绝旧0.1.80。
- 没有重启常驻应用；当前运行进程的版本及正式设置页 **待验收**。
- 旧版恢复副本：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.80-80-20261115-120754.app`。
- 保留空暂存目录：`/Applications/.VoiceInput-install-0.1.81-vl9ueho8.noindex`。
- 测试临时音频、配置副本、独立用量与诊断、pasteboard和随机偏好域按测试脚本清理。Web演示页已关闭，Vite测试服务已停止（主动结束，退出130）。工具与构建缓存留在忽略目录；正式环境文件未复制到新仓库。没有删其它工作区。
- 未覆盖：原生系统页真实版本、全部真实导航/保存重开、实体Fn、真实麦克风/AirPods切换或断连恢复、跨应用文本输入/取消、可听提示音；未配置供应商；缺少VOICEINPUT_MIXED_LANGUAGE_*和VOICEINPUT_LIGHTWEIGHT_*的专项矩阵；持续性能分位值。
- 下一步验收需在可确认不干扰前台的方式下进行，或由用户自行操作页面/输入。现阶段保留本地分支，按项目门禁不推送、不创建PR，不宣称完整任务完成。

## 交付报告检查

REPORT-UI：隐藏浏览器打开离线HTML，1280px视口无横向溢出，2张内嵌图片加载成功，顶部通过项和未通过项均可见。所有本地链接存在，无外部图片、字体或脚本。浏览器页已关闭，临时预览服务随后停止。此项只检查报告本身。

![REPORT-UI - 离线报告顶部结果与限制](evidence/report-preview.jpg)

代码提交：58b34e0（存储修复）、d99e529（回归与快捷键）、ca9e52b（0.1.81发布）、8a21cd9（专项集成）。原始记录见 evidence/source-commits.json。

归档说明：shortcut-coverage.log、storage-red.log仅去除工具输出的行尾空格以通过Git格式检查；保留全部诊断行、数值与原退出状态。
