# 改写动画四方案预览检查

日期：2026-11-01。结论：本轮网页预览检查通过，设计仍待用户确认。设计契约见 `loading-review-interaction.md`，依赖清单及用例见 `test.md`。本轮只检查网页预览，未开始原生应用集成测试。

使用后台内置浏览器和本机 `127.0.0.1:8779/loading-review-preview.html`。数据为固定演示句，无真实录音、转写、凭据或目标应用写入。无新增环境变量和账号。浏览器运行库仍使用固定版本 CDN；不声明独立页面离线可用。

视口为 736 × 660 和 320 × 760，窄屏预览实际可用宽度为 288 px。所有浏览器操作在隐藏页面通过 DOM 执行，没有启动或操作原生应用，也没有使用用户鼠标、键盘焦点、剪贴板或麦克风。

## 用例结果

| 用例 | 对应要求与输入 | 预期 | 实际结果 | 耗时与状态 |
| --- | --- | --- | --- | --- |
| L-01 | LR-02、03、05，四候选分别查看活动、完成、取消 | 三态外框及终态文案布局一致 | 12 次测量均为 x=292、y=89.594、120 × 36；图标均在 x=318、y=96.594，22 × 22；文字槽均在 x=347、y=99.141，宽 39；每个候选只有一个浮窗宿主 | 5,478 ms，通过 |
| L-02 | LR-01、02、04，播放贪吃蛇完整流程 | 准备、录音后只出现连续活动动画，再进入完成 | 观测准备、录音、活动、完成、隐藏；没有 `.processing` 中间界面；活动和完成均为 120 × 36；6534 ms 时勾完整、圈 0.699、文案透明，结果已出现；6860 ms 收起后保留结果 | 7,042 ms，通过 |
| L-03 | LR-03、04，慢放完成并在圈与文案阶段暂停 | 勾先画，圈后画，圈完整后才显示文字 | 80 ms：勾 0.891、圈 0、文案 0；132 ms：勾 1、圈 0.353、文案 0；266 ms：圈 1、文案 0.930；500 ms 完整定格。整个过程图标与文字槽位置不变 | 2,881 ms，通过 |
| L-04 | LR-05，播放三个新增候选 | 动画各有不同的编辑动作，随后进入共同完成反馈 | 游标候选删除“嗯，”、将“可以”前移 24 px 并显示句号；逐行候选第一行完成、第二行画至 0.852、小笔在第二行；词块由“句语化优”排列为“语句优化”。三个方案均自然进入完成，4460 ms 收起并保留模拟结果 | 17,759 ms，通过 |
| L-05 | LR-01、02，录音 Esc、点击录音浮窗结束、活动 × 与 Esc | 两种取消不写文字，结束录音直接进入活动动画 | 录音取消在 500 ms 后收起且结果为空；点击整个录音浮窗直接进入活动动画；活动 × 和 Esc 均取消并保持结果为空。录音到取消仍有原有收拢过程，进入紧凑态后尺寸固定 | 与 L-06 合计 10,304 ms，通过 |
| L-06 | LR-02、05，暂停后变速、切换候选、完成中重播 | 进度保留，不自动播放另一候选，旧会话不关闭新会话 | 暂停及变速前后会话时间都是 1121 ms，词块位置完全相同；WAAPI 暂停结算有 4 ms 差值，未重置。切换后四候选均不运行，返回保留暂停进度；完成中重播完整流程仍能进入新活动阶段 | 同上，通过 |
| L-07 | LR-02、03、05，深色窄屏与页面内减少动态效果 | 无溢出，颜色跟随，减少动态效果仍可完成 | 四候选 clientWidth/scrollWidth 均为 288；紧凑窗 120 × 36，录音 288 × 80；深色底为 rgb(48,48,51)，正文 rgb(242,242,244)。减少动态效果下 200 ms 与 2251 ms 的活动图形完全相同，动画时钟为 0；完成直接显示完整勾圈与文案 | 9,683 ms，通过 |
| L-08 | LR-01 至 05，脚本、运行错误、截图和最终文件 | 可加载，片段与预览一致，无错误 | `node --check` 退出 0；浏览器 error 为 0；33,303 字节片段与独立预览内容一致；无转义 HTML、手写图标 SVG 或网络请求代码；61 条检查记录、14 张 JPEG 均已保存，图片逐张查看 | 最终结构校验 22 ms，通过 |

浏览器用例操作合计 53.147 s，不含设计、初始加载、文档、图片审阅和清理。以上时间是预览操作时间。3.96 s 活动阶段是演示时长，500 ms 是本轮完成反馈设计值，均不是原生模型性能实测。

原始测量为 `evidence/loading-review/checks.json`。成功结果固定为“明天下午三点开会。”；取消结果为“尚未输入文字”。这些只证明预览状态，不证明真实跨应用写入或模型取消。

## 浏览器截图

以下截图均来自本轮隐藏浏览器。浮窗外的评审按钮、尺寸文字及模拟输入框不属于产品。

![L-01 - 贪吃蛇活动窗口，120 × 36](evidence/loading-review/0-working.jpg)

![L-01 - 完成使用绿色勾圈和已完成文案](evidence/loading-review/0-completed.jpg)

![L-01 - 取消图标和文案与完成对齐](evidence/loading-review/0-cancelled.jpg)

![L-04 - 游标精修开始前的固定演示文本](evidence/loading-review/1-working.jpg)

![L-04 - 游标精修已删冗词并补句号](evidence/loading-review/1-animation.jpg)

![L-04 - 逐行润色开始前](evidence/loading-review/2-working.jpg)

![L-04 - 逐行润色正在处理第二行](evidence/loading-review/2-animation.jpg)

![L-04 - 词块重排开始前](evidence/loading-review/3-working.jpg)

![L-04 - 词块排列为语句优化](evidence/loading-review/3-animation.jpg)

![L-03 - 画圈阶段没有已完成文字](evidence/loading-review/completion-circle-before-text.jpg)

![L-03 - 绿圈完成后才出现已完成](evidence/loading-review/completion-text-after-circle.jpg)

![L-07 - 深色窄屏的活动窗口](evidence/loading-review/narrow-dark-lines.jpg)

![L-07 - 深色窄屏的完整成功状态](evidence/loading-review/narrow-dark-completed.jpg)

![L-07 - 深色窄屏录音保留现有布局](evidence/loading-review/narrow-dark-recording.jpg)

## 命令、异常与清理

```text
python3 /Users/panghu/.codex/plugins/cache/openai-bundled/visualize/1.0.66/skills/visualize/scripts/render.py /Users/panghu/.codex/visualizations/2026/11/01/01a19766-72bc-7840-b1c0-527218dd545c/voice-input-loading-review.html /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact/loading-review-preview.html
python3 -m http.server 8779 --bind 127.0.0.1 --directory /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact
node --check
git diff --stat -- mac-app
```

渲染退出 0，仅提示导出页面需核对 `window.openai` 使用范围；片段只使用 `widgetState` 和 `setWidgetState`，未使用其他宿主动作。脚本检查和最终几何、文字顺序、图片、预览一致性断言均退出 0。没有浏览器运行错误，也没有失败后替代为静态通过的情况。

隐藏测试页已关闭，视口及主题模拟已恢复，本机 HTTP 服务已停止。没有外部数据写入或需清理的业务数据。`git diff --stat -- mac-app` 无输出，本轮未修改、构建、升级或安装原生应用。

## 未覆盖项和下一步

真实系统“减少动态效果”、VoiceOver、原生透明材质、NSPanel 的屏幕位置和非激活行为、物理麦克风、真实 ASR/改写服务、跨应用输入以及取消竞态均未执行，仍属于 `test.md` 的 N-01 至 N-04。页面开关的通过不代替这些验收。

下一步是用户评审四种活动动画及新的完成文案时序。完整流程得到确认后再实施原生应用，随后执行项目要求的版本、Release、稳定签名、ZIP、正式安装和真实 UI 验收。
