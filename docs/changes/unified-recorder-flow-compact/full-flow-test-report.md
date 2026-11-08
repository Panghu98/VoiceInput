# 贪吃蛇完整流程预览检查

日期：2026-11-01。结论：正常完成、两条取消分支、手动结束录音、先勾后圈、紧凑外框一致、慢放暂停、重播和页面内减少动态效果通过浏览器检查。原生应用未修改，等待用户确认整套流程。

## 环境与依赖

后台 Codex 内置浏览器访问 `http://127.0.0.1:8778/full-flow-preview.html`。使用 736 × 680、320 × 680 视口，没有抢占用户前台窗口、鼠标或键盘。只使用虚构句子“嗯，明天下午三点开会。”，没有音频、模型请求、凭据、剪贴板或真实目标应用输入。

依赖沿用 `test.md`，无新增账号、权限或变量。网页运行库仍由固定版本 CDN 加载，不声明独立页面离线可用。安装包基线只读核实为 0.1.65 (65)，主二进制与参考工作区 dist 一致。

原始读数保存在 `evidence/full-flow/checks.json`。外框为网页实际渲染矩形，单位是 CSS px；原生 pt、焦点和材质需要另外验收。

## 用例与结果

| 用例 | 关联需求 | 输入、操作与预期 | 实际输出及约束 | 耗时、状态 |
| --- | --- | --- | --- | --- |
| F-01 | REQ-01、02 | 四态定格，核对外框与宿主数量 | 录音 288 × 80；改写、完成、取消外框全部为 x=292、y=96、120 × 36；三个紧凑内容区域同样完全相等。始终只有一个宿主 | 2.57 s；通过 |
| F-02 | REQ-01、04 | 播放完整正常流程 | 依次读取到准备、录音、识别收尾、改写、完成、隐藏；改写和完成实际外框一致；完成态读取时勾=1、圈=0.493，模拟输入框已有结果；6660 ms 演示时间后自然结束 | 7.54 s；通过 |
| F-03 | REQ-01、03、04 | 从头播放录音中取消、改写中取消 | 录音取消收拢后外框 120 × 36，演示时间 1900 ms 结束；改写取消外框同坐标同尺寸，5060 ms 结束；两者均不写入文字 | 与 F-04 合计 10.73 s；通过 |
| F-04 | REQ-03 | 点原有录音卡片结束，再点改写 ×；录音时按 Esc | 点卡片进入处理和改写，× 取消；另一次 Esc 取消录音。两条手动路径结果为空 | 同组；通过 |
| F-05 | REQ-05 | 改写时暂停、开启 0.25 倍速、继续并 Esc 取消 | 调速前后均停在 2921 ms、第 1 步、蛇头 transform 30,12；继续后可取消且结果为空 | 与 F-06、07、08 合计 10.28 s；通过 |
| F-06 | 先勾后圈要求、REQ-04 | 单独慢放完成反馈 | 51 ms 时勾 0.567、圈 0，文字已出现；随后勾 1、圈 0.326；描画顺序符合要求 | 同组；通过 |
| F-07 | REQ-05 | 完成动效中重新播放 | 新会话在 504 ms 进入录音，结果清空，没有被旧反馈关闭 | 同组；通过 |
| F-08 | REQ-01、02、05 | 深色、320 px 窄屏下逐态比较 | 四态 clientWidth=scrollWidth=288；录音仍 288 × 80，其余仍 120 × 36，底色均 rgb(48,48,51) | 同组；通过 |
| F-09 | REQ-04、05 | 减少动态效果；句子未说完即结束录音 | 只捕获“嗯，明天”，最终仅写入“明天”；改写期间小蛇始终第 0 步；完整流程自然结束，单独完成态直接勾=1、圈=1 | 8.20 s，含检查等待异常恢复；通过 |
| F-10 | REQ-01 至 05 | 脚本语法、浏览器错误、源与包装页、截图 | node --check 退出 0；浏览器 error 列表为空；包装页包含完整源；截图存在且可读取 | 命令退出 0；通过 |

以上核心浏览器操作组合计约 39.32 s，不含初次加载、制作、文档、图片审阅和环境恢复。每个演示时间都是预览定义，不是原生窗口或云端请求耗时。

F-09 请求等待 4500 ms，但检查接口将单次等待截断为 3000 ms，未捕获短暂完成态。随后直接读取该会话的自然结束结果，再单独播放减少动态效果的完成态并保存截图。没有用超时伪报产品失败，也没有用静态代码代替最终界面观察。

## 截图

![F-02 - 正在准备，保留现有提示与外框](evidence/full-flow/starting-flow.jpg)

![F-01 - 正在听，保留标题、波形、时间和转写区域](evidence/full-flow/recording-light.jpg)

![F-01 - 贪吃蛇改写，120 × 36](evidence/full-flow/rewriting-light.jpg)

![F-02 - 正常流程中贪吃蛇吃点游走](evidence/full-flow/rewriting-flow.jpg)

![F-01、06 - 完成反馈，绿色勾与绿色圆圈](evidence/full-flow/completed-light.jpg)

![F-01、03 - 取消沿用既有图标与文案，外框与改写完全一致](evidence/full-flow/cancelled-light.jpg)

![F-08 - 深色窄屏录音，仍为 288 × 80](evidence/full-flow/recording-narrow-dark.jpg)

![F-08 - 深色窄屏改写，仍为 120 × 36](evidence/full-flow/rewriting-narrow-dark.jpg)

![F-08 - 深色窄屏取消，沿用已取消反馈](evidence/full-flow/cancelled-narrow-dark.jpg)

![F-09 - 减少动态效果时直接显示完整勾圈](evidence/full-flow/completed-reduced-dark.jpg)

## 命令与清理

```text
python3 /Users/panghu/.codex/plugins/cache/openai-bundled/visualize/1.0.66/skills/visualize/scripts/render.py /Users/panghu/.codex/visualizations/2026/11/01/01a19766-72bc-7840-b1c0-527218dd545c/voice-input-snake-full-flow.html /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact/full-flow-preview.html
python3 -m http.server 8778 --bind 127.0.0.1 --directory /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact
node --check
```

脚本检查读取源文件 script 块作为标准输入，生成和语法检查均退出 0。生成器只提醒核实 window.openai；本页只调用 widgetState/setWidgetState，没有外部消息或业务写入。准备检查阶段的一次路径通配符没有匹配文件，随后按已确认的 `VoiceInputCore/ProcessingFeedback.swift` 读取，不影响预览。

后台测试页、本地服务已关闭，视口和深色模拟已恢复。既有用户改动、应用源码、配置、版本和安装包保留。

## 待验收

本轮是用户要求的确认前预览。真实系统减少动态效果、VoiceOver、玻璃材质、原生焦点、快捷键、物理麦克风、模型请求、写入与取消竞态仍未验收；后续正式发布也尚未开始。先取得用户对完整 UI 流程的确认，再执行原生实施和 `test.md` 中 N-01 至 N-04 的检查。
