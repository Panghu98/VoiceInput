# 参考依据与观察边界

读取日期：2026-10-24。只读取应用代码和非敏感界面，不读取账号值或真实历史。

## 声流基线

本轮以 `/Users/panghu/work/voice-input-fix-airpods-latency` 中安装版0.1.61对应界面源码为依据：

- `mac-app/Sources/VoiceInput/HomeView.swift`：现有主卡、输出模式、最近结果、复制和历史入口。
- `mac-app/Sources/VoiceInput/AppTypography.swift`：24/16/14/13pt层级。
- `mac-app/Sources/VoiceInput/FluidRecorderCard.swift`：288×80录音、120×36紧凑胶囊、288×44详细反馈，处理图标、系统材质与减少动态效果。
- `mac-app/Sources/VoiceInput/RecorderOverlayWindowController.swift`：非激活浮层、固定宿主及定位。
- `mac-app/Sources/VoiceInputCore/ProcessingFeedback.swift`：总反馈500ms、约300ms图标落定；处理、改写、普通完成和详细结果语义。
- `mac-app/Sources/VoiceInput/ApplicationModel.swift`：真实状态、模式、结果、写入与取消门禁。
- `docs/changes/recorder-animation-pace/prd.md`：0.1.54把总反馈从300ms改到500ms，覆盖更早文档。

主目录中的旧应用源码不是当前安装基线；本轮只在主目录的新变更文件夹交付设计资料，未修改原生应用。

## 第二版的 Mac 原生风格依据

用户要求重新设计整体风格后，先读取已打开的声流“录音与输入”窗口。该操作仅后台读取与截图，未切换页面、激活窗口或启动麦克风。主页结构另外依据当前工作树的 HomeView.swift，不能把设置页截图当作主页实测。

![当前声流 - 原生窗口与控件风格参照](evidence/native-current-style.jpg)

采用已安装的两个 skill，并核对了其上游仓库。本轮没有新增安装或更新 skill。

|Skill|本轮用途|本地指令与来源|
|---|---|---|
|macos-design-guidelines|窗口、侧栏、工具栏、控件间距和分组约束|[本地SKILL.md](/Users/panghu/.codex/skills/macos-design-guidelines/SKILL.md)；[上游仓库](https://github.com/leny/macos-design-guidelines-skill)|
|swiftui-expert-skill|核对方案能直接使用原生SwiftUI控件，保留现有导航和系统语义色|[本地SKILL.md](/Users/panghu/.codex/skills/swiftui-expert-skill/SKILL.md)；[上游仓库](https://github.com/AvdLee/SwiftUI-Agent-Skill)|

设计工作流继续使用 [design-interactions](/Users/panghu/.agents/skills/design-interactions/SKILL.md) 的既有设计系统优先规则。通用skill示例尺寸不覆盖声流已经明确使用的28pt外距与24pt模块间距。

第二版撤回第一版的品牌区、大键帽、首屏大卡、下划线结果标签和装饰阴影。保留当前紧凑语音输入卡、独立输出模式、细分隔线和原生按钮。状态浮层仍沿用既有尺寸、材质和500ms终态反馈。

Apple HIG 的 [macOS设计入口](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos) 也已核对到官方页面，但正文读取受动态页面及Markdown类型限制。本轮具体参数来自当前源码、实际窗口和本地skill，不声称已完整读取该网页。

## Typeless 参考

参考对象为已安装Typeless的提取应用资源。目录：`/tmp/typeless-rea-20261023/extracted/dist/renderer/static/js/`。偏移是从0开始的Python Unicode字符位置，不是字节地址。

|文件与定位|观察|本稿采用方式|
|---|---|---|
|`bKVmBUq2.mjs`，`Hf1`约7256963，`gy1`约7661493|210px导航；主页按是否新用户分支|保留声流原导航，仅参考主页入口层级|
|同文件`sy1`约7641000、`Vy1`约7660550|显眼快捷键与功能教学、应用场景卡|突出当前快捷键；不引入营销卡|
|同文件`ty1`约7636200、`$j1`约7630000|旧用户首页2×2统计与活动热图，右列186px入口|第三版借鉴数字/单位/标签层级，仅加入用户指定的今日字数与速度；不复制热图|
|`juYOhWy9.mjs`，`Sa`约198500–205450|胶囊随状态变化，约200ms形变，录音与处理共享位置|维持声流固定锚点及220ms现有收拢|
|同文件`Ra`约209000–218900、`Gi`约31000–33700|Thinking文字扫光与持续工作反馈|以声流蓝色图标内三条错相运动表达等待，正文稳定|
|同文件`Ke`约207967|按时间估算背景进度：1秒80%、2秒90%、10秒99%|不采用，声流没有真实完成百分比|
|同文件`WEBSOCKET.REFINE_COMPLETED`约145450、退出finishing逻辑|状态先收到完成事件，再异步交付文字；退出尾动画约350ms，ESC也可触发|不照搬完成语义，保留声流写入返回之后的成功门禁|

Typeless并没有在上述代码中提供独立的“正在改写/已成功写入”文字状态。其录音右侧勾是结束按钮，不能当作已写入成功图标。

后台读取Typeless当前窗口只获得Status浮层，截图为空。未主动打开可能激活主窗口的入口，未启动Typeless麦克风或真实改写；因此主页与动效参考属于静态实现分析，未宣称完成Typeless真实动画观察。声流稿件为独立设计，不复制Typeless素材。


## 第三版的统计参考与数据核对

用户补充要求：今天输入多少字、输入速度。保留第二版Mac风格，新增两项摘要；新的评审入口为 [preview-macos-stats.html](preview-macos-stats.html)。

### Typeless 已确认与未确认

以下来自上述本地已安装资源，未读取用户实际数值或调用其服务端。

|源码定位（0起始字符偏移）|已确认内容|本次设计的边界|
|---|---|---|
|`DWYBoLyf.js` 27602–28020|中文“口述字数”“字”“平均口述速度”“每分钟字数”；另有节省时间和总口述时间|参考前两项的信息层级，不增加后两项|
|`bKVmBUq2.mjs` `gO` 7627285|直接读取服务端 `total_words`、`avg_wpm`、`total_audio_seconds`、`mins_saved`|不能由前端推断速度公式|
|同文件 `h9` 7628220、`Ga` 7629278、`$j1` 7629934|2×2卡片，数字24px、单位12px、标签14px、左对齐；无数据时显示`--`|声流使用更紧凑的两列原生分组，不照搬四卡布局|
|`1uHho0F_.js` `ku` 230662|`/user/usage_stats`请求的params为空；前端未传日期范围|不声称Typeless这些统计就是“今日”|

英文资源是words/WPM，中文翻译为字。翻译不能证明其中英文混合计数算法。热图的日期范围来自另一接口`/user/insights`，不得当成统计卡范围。“过去7天”翻译键也不能证明首页已使用它。声流的本机今日范围和按音频时长加权公式，是本轮独立定义的设计契约。

### 声流可复用与需新增

源码根目录仍为 `/Users/panghu/work/voice-input-fix-airpods-latency/mac-app/Sources/`，只读代码，不读取实际统计JSON、历史、音频或账号信息。

|源码|现有事实|实现含义|
|---|---|---|
|`VoiceInputCore/DailyCharacterStatistics.swift:4`|非空正式最终文本使用Swift `String.count`，现有按日总量|保留兼容，标签“今日输入”配“按生成文字统计”；不是成功写入量|
|同文件52附近|只保存版本和`dailyTotals`|新增有时长样本字数/时长两个日聚合；旧数据不可补算速度|
|`VoiceInputCore/InputHistory.swift:3`|历史没有录音时长，且可关闭/删除/条数截断|不依赖历史反推速度或总字数|
|`VoiceInput/ApplicationModel.swift:2059`|统计在最终生成后、写入成功判断前提交|含正常、待粘贴和仅保留；取消、空结果、识别失败、QA不计；复制不重复|
|同文件2560附近|界面录音秒数以Timer回调加一|不能用它作为精确速度分母|
|`VoiceInput/RecorderPCMConverter.swift:19–23,109`|规范PCM为16kHz、单声道、Int16，即32000字节/秒|由唯一音频数据总长度得时长；不能按网络重试次数累计|
|`VoiceInput/ApplicationModel.swift:1201`及`RecordingAudioDeliveryGate`|交付ASR的统一入口包含早期缓冲与停止尾包|建议在此建立本次统计时长，再与生成完成同步提交|

实际采到的静音仍占时长；尚未产生采样的启动等待不占时长。这一指标不是纯说话语速，也不是触发到写入的端到端速度。统计读失败时需与真实零值区分，不能沿用现有的可能显示0的降级结果冒充有效数据。
