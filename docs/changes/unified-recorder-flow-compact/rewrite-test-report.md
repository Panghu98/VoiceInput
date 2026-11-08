# 改写候选与勾圈动效检查

日期：2026-11-01。结论：四种改写候选、统一勾圈顺序、固定尺寸、取消路径和页面内减少动态效果通过浏览器预览检查。系统偏好模拟未传入内嵌预览，自动跟随系统这一项保留待验收。没有修改、构建或安装原生应用。

## 环境与数据

使用后台 Codex 内置浏览器，地址为 `http://127.0.0.1:8776/rewrite-preview.html`；视口为 736 × 640 和 320 × 640。没有激活用户窗口、移动用户鼠标或向其他应用输入。

依赖、权限和数据范围沿用 `test.md`。只使用虚构输出“明天下午三点开会。”；没有麦克风、ASR、模型服务、账号、凭据、剪贴板或真实目标应用。没有新增环境变量。独立页面的运行库来自固定版本 CDN，未宣称离线可用。

原始检查数据为 `evidence/rewrite/checks.json`。测量使用浏览器 CSS 像素，不等于原生 NSPanel 的点数或实际显示性能。

## 用例与结果

| 用例 | 关联需求 | 输入、操作与预期 | 实际输出 | 耗时与状态 |
| --- | --- | --- | --- | --- |
| R-01 | REQ-01、02 | 四版分别查看改写、完成、取消；尺寸和外框位置固定 | 12 个状态全部 120 × 36；同一视口测得 x=292、y=108；完成图标中心均距左侧 60；浅色勾、圈同为 rgb(37,120,61) | 与 R-02 合计 18.51 s；通过 |
| R-02 | REQ-01、04 | 每版自然播放改写到完成 | 四版均在演示时间 2700 ms 后收起，保留固定模拟结果；无宿主回写重置 | 同组；通过 |
| R-03 | 本轮“先勾后圈”要求、REQ-04 | 慢放并暂停，检查先画勾、后画圈、最终定格 | 实时读取 61 ms：勾 0.682、圈 0；截图定格 89 ms：勾 0.984、圈 0；179 ms：勾 1、圈 0.743；300 ms：两者均 1。61 ms 时模拟结果已出现 | 约 5.03 s，含两次截图时机调整；通过 |
| R-04 | REQ-03、04 | 播放中点击产品 ×；另一次按 Esc | 两条路径均收起，结果为“尚未输入文字”，播放已结束 | 与 R-05 合计 5.67 s；通过 |
| R-05 | REQ-05 | 播放后切换候选、返回、继续 | 离开时暂停在 300 ms；返回仍为 300 ms 且未自动播放；继续后自然到 2700 ms，结果正确 | 同组；通过 |
| R-06 | REQ-02、05 | 深色完成态及四版窄屏改写态 | 深色底色 rgb(48,48,51)，勾与圈均 rgb(109,221,145)；四版 clientWidth=scrollWidth=288，无横向溢出，产品仍 120 × 36 | 与 R-07 合计 5.42 s；通过 |
| R-07 | REQ-05 | 开启页面内减少动态效果，再播放完成 | 动效开始后第一次读取即勾=1、圈=1，结果正确，最终完整定格 | 同组；通过 |
| R-08 | REQ-05 | 通过浏览器模拟系统 prefers-reduced-motion | 内嵌预览 matchMedia 仍返回 false；没有把系统模拟当作已通过 | 约 1.83 s（含收尾检查）；阻塞于偏好模拟，原生系统行为待验收 |
| R-09 | REQ-01 至 05 | 脚本语法、浏览器错误、截图和生成文件检查 | node --check 退出 0；浏览器 error 列表为空；预览源与包装页一致；图片文件可读取 | 命令退出 0；通过 |

上述浏览器操作组合计约 36.46 s，不含初次加载、设计制作、文档或图片审阅。每例未单独计时的部分明确使用操作组耗时；演示时间不是原生性能数据。

R-03 首两次暂停发生在 99 ms 和 95 ms，已进入画圈阶段，因此未用它们证明“画勾时圈为零”；原始记录保留为 `capture-attempt-*`。后续获得 61 ms 实时读数和 89 ms 的暂停截图。没有修改动效时长来配合测试。

## 实际截图

以下为后台预览实际截图，使用固定虚构文本。外部控制按钮不属于正式浮窗。

![R-01 - 节点接力，改写中，120 × 36](evidence/rewrite/relay-rewriting-light.jpg)

![R-01 - 游标改写，改写中，120 × 36](evidence/rewrite/cursor-rewriting-light.jpg)

![R-01 - 括号脉冲，改写中，120 × 36](evidence/rewrite/brackets-rewriting-light.jpg)

![R-01 - 双向环路，改写中，120 × 36](evidence/rewrite/loop-rewriting-light.jpg)

![R-03 - 89 ms，先画绿勾，圆圈仍不可见](evidence/rewrite/success-check-first.jpg)

![R-03 - 179 ms，绿勾完整，绿圈顺时针画出](evidence/rewrite/success-circle-second.jpg)

![R-03 - 完整绿色勾与圆圈，居中定格](evidence/rewrite/success-finished.jpg)

![R-04 - 取消反馈，红色叉号且没有写入文字](evidence/rewrite/loop-cancelled-light.jpg)

![R-06 - 深色完成，勾与圆圈使用同一绿色](evidence/rewrite/completed-dark.jpg)

![R-06 - 320 px 宽度的深色括号脉冲](evidence/rewrite/brackets-narrow-dark.jpg)

![R-07 - 窄屏与页面内减少动态效果，直接显示完整图标](evidence/rewrite/completed-narrow-reduced.jpg)

## 命令与清理

```text
python3 /Users/panghu/.codex/plugins/cache/openai-bundled/visualize/1.0.66/skills/visualize/scripts/render.py /Users/panghu/.codex/visualizations/2026/11/01/01a19766-72bc-7840-b1c0-527218dd545c/voice-input-rewrite-variants.html /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact/rewrite-preview.html
python3 -m http.server 8776 --bind 127.0.0.1 --directory /Users/panghu/work/voice-input/docs/changes/unified-recorder-flow-compact
node --check
```

脚本检查从预览源的 script 块读取标准输入。生成器仅提醒核实 window.openai，预览只使用 widgetState/setWidgetState，没有外部消息或写入能力。浏览器深浅色与动态偏好模拟已清除，视口已恢复，测试页和本地服务已关闭。

正式原生界面、系统减少动态效果、真实写入后的触发时机、取消竞态、麦克风和模型边界仍按 `test.md` 的 N-01 至 N-04 待验收。本轮是设计稿，没有以预览代替安装包、发布或原生验收。
