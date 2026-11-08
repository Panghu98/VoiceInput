# 声流紧凑化交互重构（v4）预览验收报告

日期：2026-11-06。状态：v4 紧凑高密度重构版后台无头验收通过，待用户评审。

本轮针对用户“整体不够紧凑、留白较多、布局与模块合理性需再分析”的反馈，完成了空间密度重构与模块重组：日常窗口从 `1120×750` 收敛至 `900×500`，独立设置面板从 `950×638` 收敛至 `740×442`，全部 8 个主视图与设置页均实现一屏完整展示（`scrollHeight === clientHeight`，0 px 纵向溢出与 0 px 裁切）。

## 运行环境与外部依赖配置状态

- **运行环境**：macOS（本地回环 `http://127.0.0.1` 静态服务 + 后台无头 Chrome `--headless=new --hide-scrollbars`，全程未激活任何前台窗口或占用鼠标键盘焦点）。
- **外部依赖与配置状态**：仅验证离线 HTML 原型（`REQ-007`）；无云端 API、无真实模型调用、无系统麦克风/辅助功能权限请求、无系统剪贴板写入。所有密钥（`demo-asr-key`、`demo-llm-key`）、转写文本与 92 天统计数据均为固定脱敏演示样例。
- **执行命令与退出状态**：
  - `node /Users/panghu/.gemini/antigravity/brain/ac77d728-6a20-4531-8700-155470182057/scratch/verify-v4.mjs` → 退出码 `0`。
  - 结构化结果输出：`docs/changes/typeless-settings-separated/evidence-v4/ui-results.json`。
  - 总耗时：`1.288 秒`（单用例耗时 `64 ms` 至 `575 ms`）。

## 用例与需求映射、结果与耗时

| 用例 ID | 关联需求 | 输入与操作 | 预期输出与约束 | 实际输出 | 结果 / 耗时 |
| --- | --- | --- | --- | --- | --- |
| `V4-HOME-01` | REQ-001 / 002 / 005 | 打开主页，检查三层紧凑工作台尺寸、原声对照、模式切换，并从统计、设置、关闭窗口状态点击右上角波形图标 | 窗口 `900×500`，内容区不滚动（`486===486`），显示最近输入与原声对照；3 条路径点击图标均回唯一主页 | `win: 900×500`，`mainClientH=486, mainScrollH=486`，`backFromStats/Settings/Closed=true`，`windowCount=1` | 通过 / `78 ms` |
| `V4-STATS-01` | REQ-005 / 008 | 切换至统计页，检查今日 ASR/LLM 双卡、92 天堆叠柱状图及选中日切换（11-03 与 11-04） | 92 根柱完整显示，内容区零纵向溢出（`486===486`），日期明细随选中日更新 | `bars=92`，`mainClientH=486, mainScrollH=486`，11-03 合计 `8,668 token`，11-04 合计 `8,460 token` | 通过 / `66 ms` |
| `V4-DICT-01` | REQ-002 | 切换至词典页，在行内快速输入框输入 `SwiftUI` 并执行快速添加 | 免弹窗直接入库，双列网格显示 4 个词条，底部保留常用词一键推荐胶囊，零纵向溢出 | `cards=4`，`mainClientH=486, mainScrollH=486` | 通过 / `64 ms` |
| `V4-HIST-01` | REQ-002 / 009 | 切换至历史页，测试模式筛选胶囊（`翻译` / `全部`），并在设置中将保留期改为 `1 天` | 默认 5 条带行内原声对照；筛选 `翻译` 为 1 条；改为 `1 天` 后仅留今日 2 条，统计图表不受影响 | `totalRows=5, transRows=1, oneDayRows=2`，`mainClientH=486, mainScrollH=486` | 通过 / `87 ms` |
| `V4-SET-MODELS` | REQ-003 / 006 / 007 | 打开“设置 → 模型”，检查对话框尺寸、右上角状态胶囊、页头导入导出按钮、完整模型码可读性及草稿保留 | 对话框 `740×442`，`scrollHeight===clientHeight===440`，`导入配置…` 位于页头不裁切，关闭重开保留未保存草稿 | `dlg: 740×442`，`mainClientH=440, mainScrollH=440`，`importVisibleInHeader=true`，`draftPreserved=true` | 通过 / `82 ms` |
| `V4-SET-INPUT` | REQ-003 / 010 | 切换至“设置 → 录音与输入”，检查快捷键与麦克风设备分组 | Inset Grouped 两个分组一屏完整展示，零溢出（`440===440`） | `mainClientH=440, mainScrollH=440` | 通过 / `84 ms` |
| `V4-SET-SYSTEM` | REQ-004 / 009 | 切换至“设置 → 系统”，检查合并后的“通用与历史”“权限与版本”两组及底部版本号可见性 | 消除上一版 5 分组造成的底部裁切，`#system-version` 完全位于对话框可视区内（`440===440`） | `mainClientH=440, mainScrollH=440`，`versionFullyVisible=true`，`versionText="0.1.70 (70)"` | 通过 / `84 ms` |
| `V4-SET-ABOUT` | REQ-004 | 切换至“设置 → 关于”，检查只读版本号、构建号与版本更新区域 | 显示 `0.1.70` 与 `70`，一屏完整展示（`440===440`） | `mainClientH=440, mainScrollH=440`，`ver="0.1.70"`, `build="70"` | 通过 / `80 ms` |
| `V4-MENU-01` | REQ-001 / 010 | 点击左上角“声流”应用菜单并展开“选择麦克风 ›”子菜单 | 父菜单与子菜单同时可见，当前设备勾选 | `appMenu=true, subMenu=true` | 通过 / `86 ms` |
| `V4-RESP-ALL` | REQ-006 / 008 | 切换深色模式、调整视口至 `980×680` 与 `320×680` 检查横向溢出与窄屏折行 | 深色对比度正常；`980 px` 与 `320 px` 下 `scrollWidth === clientWidth`，按钮文字不竖排挤压 | `v980: 980===980 (main 768===768)`，`v320: 320===320` | 通过 / `575 ms` |

## 渲染截图证据

`V4-HOME-01`：重构后的三层紧凑主页（`900×500 px`），消除原右侧 380 px 空白深坑，新增顶栏麦克风状态、3 列等高指标带、对称控制卡与行内原声对照。

![V4-HOME-01 - 三层紧凑主页](evidence-v4/01-home-compact.jpg)

`V4-STATS-01`：紧凑统计页，卡片标题同行展示今日总计，92 天堆叠柱状图、图例与选中日明细一屏完整呈现。

![V4-STATS-01 - 紧凑统计页与92天图表](evidence-v4/02-statistics-compact.jpg)

`V4-DICT-01`：个人词典页，支持搜索栏右侧行内快速添加、双列紧凑网格与底部常用开发/设备词汇一键入库胶囊。

![V4-DICT-01 - 词典行内快添与双列网格](evidence-v4/03-dictionary-compact.jpg)

`V4-HIST-01`：历史记录页，工具栏集成模式筛选胶囊（全部 / 轻量改写 / 翻译 / 原声），每条记录行内展示原声对照。

![V4-HIST-01 - 历史模式筛选与原声对照](evidence-v4/04-history-compact.jpg)

`V4-SET-MODELS`：独立设置面板“模型”页（`740×442 px`），右上角集成配置状态胶囊，页头放置导入/导出配置按钮，ASR 与 LLM 横排展示完整模型 code 与 API Key，彻底解决底部按钮裁切与模型名截断。

![V4-SET-MODELS - 紧凑模型设置页](evidence-v4/05-settings-models-compact.jpg)

`V4-SET-INPUT`：独立设置面板“录音与输入”页，采用 macOS Inset Grouped 分组样式。

![V4-SET-INPUT - 录音与输入设置页](evidence-v4/06-settings-input-compact.jpg)

`V4-SET-SYSTEM`：独立设置面板“系统”页，将原 5 个零散小标题整合为“通用与历史”“权限与版本”两组，底部 `当前版本 0.1.70 (70)` 完整可见、无裁切。

![V4-SET-SYSTEM - 合并分组后的系统设置页](evidence-v4/07-settings-system-compact.jpg)

`V4-SET-ABOUT`：独立设置面板“关于”页，紧凑展示品牌卡、只读版本号/构建号与检查更新区。

![V4-SET-ABOUT - 关于与版本更新页](evidence-v4/08-settings-about-compact.jpg)

`V4-MENU-01`：左上角“声流 → 选择麦克风”父菜单与子菜单同屏展开。

![V4-MENU-01 - 左上角麦克风快捷子菜单](evidence-v4/11-microphone-menu-compact.jpg)

`V4-RESP-ALL`：深色模式主页、`980 px` 视口与 `320 px` 极限窄屏设置页验证。

![V4-RESP-ALL - 深色模式主页](evidence-v4/09-home-dark-compact.jpg)

![V4-RESP-ALL - 980px 视口主页](evidence-v4/10-home-980.jpg)

![V4-RESP-ALL - 320px 窄屏模型设置页](evidence-v4/12-settings-320-compact.jpg)

## 异常修复、清理结果与未覆盖项

- **本轮发现并修复的视觉问题**：
  1. 初版双列并排模型卡在 `740 px` 对话框内会将 `volc.seedasr.sauc.duration` 截断；已改为全宽紧凑横排卡（左模型下拉框 `1.38fr` + 右 API Key `1fr`），完整显示 27 字符模型码且保持 `scrollHeight === clientHeight === 440`。
  2. 初版 `320 px` 窄屏下模型卡片头部按钮出现逐字折行；已补充 `@media (max-width: 680px)` 下 `.model-stage-head` 换行与 `.model-actions { white-space: nowrap }`。
- **清理结果**：测试完成后已关闭临时无头浏览器与测试回环进程，未修改任何系统文件或用户配置。
- **未覆盖项与下一步**：原生 SwiftUI 窗口尺寸与布局迁移、真实状态栏图标激活、持久化统计与在线更新待本版交互设计评审通过后在实现阶段执行。
