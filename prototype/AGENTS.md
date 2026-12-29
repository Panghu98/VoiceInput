# Prototype Instructions

Run the local server yourself and open the preview in the browser available to this environment. Do not give the user server-start instructions when you can run it.

Before making substantial visual changes, use the Product Design plugin's `get-context` skill when the visual source is unclear or no longer matches the current goal. When the user gives durable prototype-specific design feedback, preferences, or decisions, record them in `AGENTS.md`.

When implementing from a selected generated mock, treat that image as the source of truth for layout, component anatomy, density, spacing, color, typography, visible content, and hierarchy.

Build app UI in `src/`. Keep `.openai/hosting.json`, `worker/index.js`, `scripts/prepare-sites-build.mjs`, and `tests/sites-worker.test.mjs` intact so the same local prototype can be handed to Sites. Before a Sites handoff, run `npm run build` and `npm run test:sites`; the build must leave `dist/client/index.html`, `dist/server/index.js`, and `dist/.openai/hosting.json`.

Integration tests and evidence reports must also follow the project-level rules in `../AGENTS.md`, including user confirmation for missing external-dependency configuration and inline Markdown rendering of Computer Use screenshots.

## 声流原型设计约定

- 用户已选择第三版视觉方向，`reference-option-3.png` 是布局、密度、层级和文案的视觉真相。
- 整体保持 Superwhisper 式 macOS 原生交互语言：浅色系统材质、紧凑侧边栏、克制蓝色、底部黑色录音胶囊；不得复制其品牌、Logo 或宣传内容。
- 主界面必须突出“轻量改写”和“原声转写”的可对照、可恢复关系，不得退化为普通历史列表或数据看板。
- 核心交互必须真实可用：侧边栏导航、原声展开收起、复制、恢复原声、撤销、录音开始/取消/处理/成功。
- 原型不接真实麦克风、云端模型或系统辅助功能；用确定性模拟状态验证交互。
- 录音结束后只显示统一的“正在识别”状态；轻量改写在内部完成，不单独展示“正在轻量改写”过程。
- 录音态参考 `qa/reference-recorder-simple.png`：浅灰宽面板、横向波形、简短快捷键说明；不显示独立退出或 `×` 按钮，取消只通过 `Esc`。
- 待命、录音、统一处理、成功和取消必须共用同一个约 `410 × 89` 浅灰面板、主状态区和底部信息区；禁止某些状态退回黑色胶囊或改变外框尺寸。
- 设置页必须把云端模型拆成两个独立配置维度：ASR 模型负责“音频 → 原声转写”，改写模型负责“原声转写 → 轻量改写”；默认示例为 `qwen3-asr-flash-realtime` 与 `qwen-plus`。
- 模型名称、供应商、模型 ID 和 ASR → 改写链路只允许出现在设置页；录音浮层只显示输入状态、时长、快捷键和操作反馈，不展示任何模型配置信息。
- 设置页必须支持录制自定义录音快捷键，并允许选择“按住说话”或“按键切换”触发方式；保存后主页与录音浮层的操作提示同步使用当前快捷键。

## Apple 风格设置探索（2026-09-19）

- 用户要求先看一版完整可交互的 Apple 风格设置设计，再决定正式应用实现。
- 新设置预览入口为 `?concept=apple-settings`，组件在 `src/apple-settings/`；旧原型保留在默认入口。
- 新方向：macOS 系统字体、紧凑侧栏、分组列表、克制强调色；模型概览与编辑详情分开，普通偏好即时反馈，模型保留分阶段保存与验证。
- 当前仅为设计预览，所有模型验证、权限与系统设置使用明确标注的演示状态，不接触真实配置和密钥。

### 2026-09-19 第二轮方向反馈

- 用户认为第一版文字/字体层级过多，要求精简可见说明与字号变化。
- 新一轮优先参考 iOS / macOS 26、27 的 Liquid Glass 与最新原生控件；第一版普通灰白卡片样式不再作为视觉真相。
- 先提供三个特点不同的视觉方案供选择；选定前不替换已运行原型。

### 2026-09-19 第三轮方向反馈（覆盖第二轮材质方向）

- 禁止渐变、半透明、玻璃、背景模糊；所有界面与展示背景使用不透明纯色。
- 使用单一系统字体，以分组标题、缩进、留白、分隔线表达层级，避免过多字号和说明文字。
- 必须明确大模块、子模块、设置项的归属；模型下设语音识别与轻量改写，各自拥有独立配置、验证和保存。
- 语法校验归入轻量改写；诊断归入系统；数据与隐私聚焦本地历史和云端数据去向。
- 本轮继续提供三版结构不同的视觉方案，选定后再实现完整交互。

### 2026-09-19 已选方向与提示词编辑

- 用户选择第三轮第 1 张（纵向分组），依据为 `docs/changes/apple-settings-prototype/directions/round-3/option-1-stacked.png`。
- 在轻量改写模块添加系统提示词多行编辑和“重置为默认”；更新图为 `docs/changes/apple-settings-prototype/directions/selected-with-prompt.png`。
- 默认文本依据当前分支 SpeechPipeline.swift 中静态改写规则整理；原生尚无可编辑系统提示词，动态原声、词典、语法规则与返回结构不混入可编辑字段。
- 重置只改提示词草稿，可撤销；编辑或重置需保存当前阶段；不能覆盖语音识别、密钥或模型选择。空白提示词不能保存。
- 本阶段交付浏览器交互预览，不是原生功能发布；保存仅保留在当前页面会话。

### 2026-09-19 字体风格调整

- 用户要求切换字体风格；当前预览改用本机冬青黑体 `Hiragino Sans GB`，缺失时回退苹方。
- 保持单一字体风格与 24/16/14px 层级，统一常规400与半粗600两档字重；保留现有纯色纵向分组和交互。

### 2026-09-19 字体方案实时对比

- 用户要求提供多版可交互字体供选择；在预览工具区添加三种整页字体：系统黑体、冬青黑体、书卷宋体。
- 保持相同字号、字重、布局和设置状态，只切换字体族；切换不得清空草稿或触发保存。字体控件属于预览工具，不作为正式产品新增设置。
- 当前默认仍为冬青黑体，等待用户选择；不把试切换当作最终设计确认。

### 2026-09-19 用户字体截图（覆盖上一轮字体族方案）

- 用户提供参考截图 `docs/changes/apple-settings-prototype/directions/font-reference-user.png`，要求参考偏粗、偏深的字体效果。
- 统一系统黑体字体栈，正文深灰，改为常规400、中黑500、加黑600三种字重交互对比；中黑为默认近似参考。标题与模块名统一600。
- 仅凭截图不能确认原始字体元数据；此为视觉匹配，不宣称精确识别字体。保持字号、纯色布局和草稿。

### 2026-09-19 输入完成图标

- 用户要求重新设计较小的输入完成图标。预览采用20px纯色实心绿圆勾，取消原28px浅绿方底；使用现有Phosphor图标库。
- 录音成功状态共用InputCompleteIcon；保持410×89外框与其他状态对齐，180ms轻微入场并尊重减少动态效果。
- Apple设置预览“录音与输入 → 输入反馈”提供实际大小样例和重播动效，属于本轮设计评审入口；尚未修改原生应用。

### 2026-09-19 字体定稿与一次性图标选择

- 用户确认中黑字体，固定系统字体正文500、标题600，移除字体对比控件。
- 用户明确图标不提供个性化配置：从“录音与输入”移除图标设置项。
- 三个20px候选（实心圆勾、轻线圆勾、极简对勾）放在预览工具区的独立“图标设计评审”对话框中，可切换和重播；此控件不是产品功能。
- 选择仅用于一次设计评审，待用户明确最终方案后固定组件默认值；不持久化为用户偏好，不把点击预览当作最终确认。

### 2026-09-19 保留原输入完成小框
- 用户澄清整体继续使用原先小框，只改左侧确认icon。评审预览按原录音面板恢复约410×89内容区、18px圆角、内嵌底栏和Fn键帽，保留28px浅绿图标底框，仅替换其中18px符号。
- 沿用中黑和纯色不透明要求；不改主副文案、布局，不把设计候选放进用户设置。候选切换仅影响预览符号，最终选择前不变更录音组件默认图标。

### 2026-09-19 完成反馈整体重设计
- 用户进一步要求同时调整左侧icon和最终输入完成的完整UI，覆盖此前“只改图标”的本轮范围限制。
- 本轮交付一版整体方案：410×94纯色不透明浮窗，24px绿色圆角确认底配16px白色勾，主标题“输入完成”14px/600，说明11px/500，独立浅灰操作底栏。
- 独立预览展示演示文本回填、再次录音、处理和完成，1.4秒处理演示；沿用中黑，不提供图标个性化设置。不把演示文字回填等同真实系统插入，未改原生应用。

### 2026-09-19 最新纠正：仅修改原版完成图标
- 用户否定整体重设计，明确先用自动化查看原版交互，只调整完成状态左侧icon。上节“完成反馈整体重设计”已作废，独立重设计组件已停止挂载，移除对应样式。
- 实测原版为待命→录音波形→处理1.9秒→已输入2秒→待命，实际外框410×91（含边框）、18px圆角。保留全部原布局、文案、字体、材质与时序，不复制一套近似组件。
- 唯一视觉调整：原版成功图标使用28px浅绿底框内的18px绿色简洁对勾。文字左偏移保持54px。
- 设置预览工具区链接到默认原型的`?preview=completion`：首次直接显示真实完成组件，便于静态查看；点击后仍走原状态机和时序。不是用户个性化配置，不写入任何偏好。

### 2026-09-19 当前范围：只迭代设置UI
- 用户要求回到先前中黑字体的设置UI方案，暂不修改输入浮窗；覆盖此前所有浮窗图标与整体设计探索。
- 已撤回默认录音原型App.jsx/styles.css的浮窗改动和直达完成态入口；停止使用所有新增浮窗评审组件。
- 设置保留系统字体正文500、标题600；沿用纵向语音识别/轻量改写分组，纯色背景，通过分隔线、留白与操作区强化模块归属；保留系统提示词编辑、重置和保存。
- 本轮仍为浏览器设计预览，未改原生应用、未正式发布。
