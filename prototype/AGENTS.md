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
