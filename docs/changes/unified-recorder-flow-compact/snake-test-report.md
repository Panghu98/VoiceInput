# 贪吃蛇改写预览检查

日期：2026-11-01。结论：本轮浏览器预览的游走、吃点变长、循环、暂停、取消、完成反馈、深色窄屏和页面内减少动态效果通过检查。没有修改、构建或安装原生应用。

## 环境和依赖

后台 Codex 内置浏览器读取 `http://127.0.0.1:8777/snake-preview.html`。视口为 736 × 640 和 320 × 640。沿用 `test.md` 的浏览器与固定版本运行库依赖，无账号、权限或新增变量；没有真实音频、模型请求、密钥、剪贴板或跨应用输入。仅使用固定虚构结果“明天下午三点开会。”。

所有截图来自后台页面，没有激活用户窗口或占用用户鼠标。CSS 像素测量不能替代原生 NSPanel 验收。原始记录为 `evidence/snake/checks.json`。

## 用例结果

| 用例 | 关联需求 | 输入、操作与预期 | 实际输出及限制 | 耗时与状态 |
| --- | --- | --- | --- | --- |
| S-01 | REQ-01、02 | 查看改写初始状态和完成、取消；保持尺寸 | 三态均 120 × 36；736 宽度下改写和完成外框均 x=292、y=108。小蛇区域 58 × 22，初始 6 节 | 初始检查约 0.12 s，终态检查并入后续组；通过 |
| S-02 | 本轮贪吃蛇要求 | 持续播放，吃点、转弯并超过一整圈 | 第 9 步吃点计数 1、长度 7；第 29 步计数 3、长度 9；第 47 步计数 5、长度仍为 9。抽查第 9 和 47 步实际方块位置均在边界内、互不重叠、相邻距离为一格 | 7.11 s；通过 |
| S-03 | REQ-05 | 暂停后读取实际位置，再开始完整流程 | 暂停仍为第 47 步，蛇头坐标 8,3，实际 transform 为 48,18；未继续移动 | 与 S-04 至 06 合计 8.83 s；通过 |
| S-04 | REQ-01、04 | 播放改写到完成并自然结束 | 演示时间 5100 ms 后收起，保留模拟结果，蛇图形不可见 | 同组；通过 |
| S-05 | REQ-03、04 | 持续改写时分别点击 ×、按 Esc | 两条路径均自然收起，播放停止，结果为“尚未输入文字” | 同组；通过 |
| S-06 | 先勾后圈要求、REQ-04 | 慢放完成图标，检查顺序和颜色 | 71 ms：勾 0.787、圈 0，模拟结果已出现；96 ms：勾 1、圈 0.049；末帧两者均 1，同为 rgb(37,120,61) | 同组；通过 |
| S-07 | REQ-05 | 持续改写时开启页面内减少动态效果，间隔观察 | 演示时钟从 696 ms 继续到 19803 ms，小蛇均停在第 3 步，实际 transform 同为 42,12；完成时勾圈直接为 1 | 两次工具操作约 3.15 s，观察间隔约 19.11 s；通过 |
| S-08 | REQ-02、05 | 深色与 320 px 窄屏 | clientWidth=scrollWidth=288；外框 120 × 36；底色 rgb(48,48,51)，蛇身 rgb(242,242,244)，勾圈同为 rgb(109,221,145)，取消叉号 rgb(255,141,148) | 并入 S-07 操作组；通过 |
| S-09 | REQ-01 至 05 | 脚本、页面错误、文件与截图 | node --check 退出 0；浏览器 error 列表为空；包装页与源文件内容一致；截图文件可读取 | 命令退出 0；通过 |

核心浏览器操作组合计约 19.21 s，不含初次加载、观察间隔、制作、文档和图片审阅。所有演示时长仅为预览值，不是模型或原生应用延迟。

检查接口没有提供 `getAnimations()`，第一次读取动画对象时报告 TypeError，尚未执行后续 UI 操作。随后改为检查页面实际坐标、可见性和暂停前后的位置，没有把该接口错误记录为产品错误。浏览器页面自身没有 error 记录。

## 截图证据

![S-01 - 初始六节像素蛇与空心食物，固定 120 × 36](evidence/snake/rewriting-static-light.jpg)

![S-02 - 吃到第一个点后七节身体，沿格子连续转弯](evidence/snake/snake-after-food.jpg)

![S-02 - 九节身体，转弯并继续向新食物移动](evidence/snake/snake-long-turn.jpg)

![S-06 - 统一完成反馈，绿色勾与绿色圆圈](evidence/snake/completed-light.jpg)

![S-07、08 - 深色窄屏，开启减少动态效果后小蛇静止](evidence/snake/snake-narrow-dark-reduced.jpg)

![S-07、08 - 深色窄屏，减少动态效果时直接显示完整勾圈](evidence/snake/completed-narrow-dark.jpg)

![S-05、08 - 深色窄屏的取消状态，没有写入文字](evidence/snake/cancelled-narrow-dark.jpg)

## 命令、清理与待验收

```text
python3 /Users/panghu/.codex/plugins/cache/openai-bundled/visualize/1.0.66/skills/visualize/scripts/render.py /Users/panghu/.codex/visualizations/2026/11/01/01a19766-72bc-7840-b1c0-527218dd545c/voice-input-snake-rewrite.html /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact/snake-preview.html
python3 -m http.server 8777 --bind 127.0.0.1 --directory /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact
node --check
```

最后一项从源文件 script 块读取标准输入。生成和语法检查退出 0。生成器提醒核实 window.openai；本预览只使用 widgetState/setWidgetState，不发送外部消息。没有新增生产依赖或配置。

后台测试页和本地服务已关闭，深色模拟和视口已恢复。原生应用、配置和已有设计候选保留。

系统 `prefers-reduced-motion` 自动跟随沿用前轮待验收状态；本轮只验证页面内开关。原生渲染、实际写入触发、取消竞态、真实设备与模型服务、正式打包安装仍属于 `test.md` 的 N-01 至 N-04，未用本预览代替。
