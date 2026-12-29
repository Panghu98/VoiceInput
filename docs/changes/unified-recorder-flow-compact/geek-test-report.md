# Geek 候选预览验证

日期：2026-11-01。结论：三个候选的后台浏览器检查通过。本报告只覆盖设计预览，未执行原生应用集成测试。

## 环境、依赖与输入

- 后台 Codex 内置浏览器；页面地址为 `http://127.0.0.1:8775/geek-preview.html`。使用 736 × 640 和 320 × 640 视口。
- 依赖与清理规则沿用 `test.md` 的预览范围。没有新增环境变量、账号、API Key、音频、剪贴板或目标应用写入。独立 HTML 的图标及提示组件使用固定版本 CDN，本轮未验证离线加载。
- 示例原文为“嗯，明天下午三点开会。”，示例结果为“明天下午三点开会。”。示例时序用于比较设计，不代表真实模型或系统延迟。
- 测试只操作后台浏览器，不点击原生应用，不抢占用户鼠标或键盘。

## 结果

| 用例 | 关联要求 | 操作与预期 | 实际结果 | 耗时、状态 |
| --- | --- | --- | --- | --- |
| G-01 | REQ-01、02 | 三版各查看四态，核对外框与图标位置 | 每版录音为 288 × 80，其余三态 120 × 36。三种紧凑状态的外框均 x=292、y=92，每版自己的图标槽坐标完全相同 | 与 G-02 的测量、截图、播放组共 19.961 s；通过 |
| G-02 | REQ-01、04 | 三版分别播放完整流程，检查完成时结果和自然结束 | 三次均在完成时显示正确结果；4100 ms 演示时间后隐藏并保留结果 | 终端 4480 ms、点阵 4441 ms、节点 4313 ms；通过 |
| G-03a | REQ-03、04 | 三版分别录音中取消 | 三次均在 1400 ms 演示时间后隐藏，模拟输入框为空 | 节点 1689 ms、点阵 1649 ms、终端 1515 ms；通过 |
| G-03b | REQ-03、04 | 三版分别改写中取消 | 三次均在 3200 ms 演示时间后隐藏，模拟输入框为空 | 节点 3390 ms、点阵 3308 ms、终端 3355 ms；通过 |
| G-04 | REQ-03 | 三版分别点击产品内取消按钮 | esc 键帽、圆形 ×、分区 × 均能取消，不写入模拟文字 | 与 G-03 操作组共 20.066 s；通过 |
| G-05 | REQ-02、05 | 深色、320 px 窄屏、减少动态效果 | 三版深色底色均 rgb(48,48,51)，主色 rgb(242,242,244)；窄屏 clientWidth 和 scrollWidth 均 288；录音仍为 288 px；过渡为 0 s | 配色和截图组约 7.20 s；通过 |
| G-06 | REQ-05 | 播放中切换候选，再切回并改慢放 | 离开的候选暂停，新候选不自动播放；位置保持 253 ms | 与 G-07、G-08 操作组共 12.688 s；通过 |
| G-07 | REQ-03、05 | 继续播放后按 Esc；结束录音后取消处理，再立即开始新流程 | Esc 取消后目标为空；新流程正常进入改写，没有被旧反馈关闭 | 同组；通过 |
| G-08 | REQ-05 | 点阵版开启减少动态效果，进入改写后暂停并对比点阵 | 25 个点的显示值相同，无活动位移 | 同组；通过 |
| G-09 | REQ-01 至 05 | JavaScript 检查、浏览器错误和截图完整性 | node --check 退出 0；浏览器 error 记录为空；15 张 JPEG 均存在并可解码 | 命令退出 0；通过 |

上述测量和交互组共约 60 s，不含制作、加载、图片审阅和文档。各用例的工具观测时间包含调用开销，不能用来推断动画物理精度。原始结果位于 `evidence/geek/checks.json`。

## 实际截图

以下为三个候选的实际浏览器截图，已查看浅色、深色和窄屏主要状态。其余完成与取消截图也保存在同一证据目录。

![G-01 - 终端光标，浅色改写与 esc 入口](evidence/geek/terminal-rewriting-light.jpg)

![G-01 - 点阵核心，浅色改写与圆形取消入口](evidence/geek/matrix-rewriting-light.jpg)

![G-01 - 流程节点，浅色阶段与分区取消入口](evidence/geek/pipeline-rewriting-light.jpg)

![G-05 - 终端光标，深色](evidence/geek/terminal-rewriting-dark.jpg)

![G-05 - 点阵核心，深色](evidence/geek/matrix-rewriting-dark.jpg)

![G-05 - 流程节点，深色](evidence/geek/pipeline-rewriting-dark.jpg)

![G-05 - 320 px 点阵候选，无横向溢出](evidence/geek/matrix-narrow-dark.jpg)

## 命令、清理与未覆盖项

```text
python3 /Users/panghu/.codex/plugins/cache/openai-bundled/visualize/1.0.66/skills/visualize/scripts/render.py /Users/panghu/.codex/visualizations/2026/11/01/01a19766-72bc-7840-b1c0-527218dd545c/voice-input-geek-directions.html /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact/geek-preview.html
python3 -m http.server 8775 --bind 127.0.0.1 --directory /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact
node --check
```

JavaScript 通过标准输入送入 node --check。生成与检查均退出 0。render.py 的 window.openai 提示已核实，本页只使用 widgetState 和 setWidgetState，不会发送聊天消息或写入外部服务。生成器提供了候选切换器，未使用全局设计 launcher，也未下载项目外设计插件。

显示模拟和视口已恢复，后台验证页与本地服务已关闭。独立文件与聊天预览不依赖本地验证服务。原有单版预览和原生应用保持原样。

本轮没有验证原生材质、浮窗焦点、物理 Fn/Esc、VoiceOver、真实服务、真实文本写入、服务取消或迟到回调。宿主可选的设计调节控件已做能力保护，本轮实际检查以独立页面的固定设计值为准。确认候选后仍需按 `test.md` 完成正式实现和发布门禁。
