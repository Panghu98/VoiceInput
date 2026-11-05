# 原生实现与验收报告

日期：2026-11-05。状态：**源码、打包、安装和后台主页检查已完成；原生点击验收阻塞，未提交或推送 GitHub。**

正式安装版本为 **0.1.71 (71)**，安装路径 `/Applications/VoiceInput.app`。已自动退出旧进程并后台启动最终构建，不需要手动重启。没有加入翻译，也没有加入通用模型协议扩展。浏览器预览的既有报告保留为 `test-report-preview-v3.md`，不能替代下列原生证据。

## 范围与环境

- macOS 27.0.1（26A434），Apple Silicon；Swift Package Release 构建。
- 分支 `codex/feat-separated-home-statistics`，独立工作区 `/Users/panghu/work/voice-input-home-statistics`。从同步后的 origin/main 接续安装版源码至 `9ad934d`，保留 0.1.70 的四个状态标签/版本改动。原工作区未被修改或暂存。
- 主页、统计、词典、历史为日常页面。设置是独立面板，包含模型、录音与输入、系统、关于。模型选择显示 code，沿用原来的服务与配置。
- 用量按本机自然日保存最近三个日历月；ASR 使用服务返回的识别时长，LLM 使用返回的 token，缺失用量明确标记。历史期限为 1 / 7 / 30 天，默认 7 天；已有显式关闭的历史开关保持关闭。
- 本次依赖清单见 `test.md`。真实边界为临时磁盘 / UserDefaults、Core Audio、签名及正式安装的 AppKit 窗口。无新账号或环境密钥，不发送云端测试请求，不采集音频。

## 验证结果

| 用例与需求 | 输入及预期 | 实际结果 / 退出状态 | 耗时 |
| --- | --- | --- | --- |
| CORE-01，REQ-003/004/008/009 | 现有核心回归与新增期限、用量、设置分类、输出模式契约 | **481 通过，0 失败**，exit 0 | 3.191 s |
| STORE-01，REQ-008/009 | 2026-11-04 终点；92 天补零、多个模型、未知用量；月底、闰年、夏令时；7 天边界、缩短为 1 天，再延长为 30 天 | 全部通过；302 + 100 秒 = 402 秒，LLM 5600 token 加一次未知；延长不恢复已清理内容；磁盘重载一致，历史清理不影响用量 | 包含于 CORE-01 |
| MIC-01a，REQ-010 | 真实 Core Audio 枚举、解析系统默认/固定设备，失联设备拒绝 | **通过**，1 个输入设备，系统默认未变，未采集音频，exit 0 | 0.058 s（用例体） |
| MIC-01b，REQ-010 | 可控后端设备选择、忙时限制、检测和窗口关闭生命周期 | **31 通过**，exit 0；此项不是硬件录音或原生菜单点击验收 | 2.449 s（脚本内） |
| COPY-01，REQ-005/009 | 已更新的简洁文案和历史开关文案约束 | 通过，exit 0；静态约束 | 0.025 s |
| RENDER-01，REQ-006/008 | 固定非敏感用量；浅深色、已知/部分/未知/零/读取失败、图表 660/820 宽 | 18 张组件图生成成功，exit 0；模型颜色区分、长 code 可读。原生 Picker 无法由 ImageRenderer 渲染，图中黄色占位不是正式窗口截图 | 5.341 s |
| REL-01a | 稳定签名策略测试、Release 构建与发布验证 | 全部通过，exit 0；身份 VoiceInput Local Code Signing；版本 0.1.71 / 71 | 0.045 / 12.883 / 0.102 s |
| REL-01b | ZIP 完整性、全新解包、同构建安装、三个主程序哈希一致 | 全部通过，exit 0；ZIP 10 项、解包验证通过，见下方 SHA-256 | 打包检查 0.315 s，安装 0.359 s |
| REL-01c | 自动退出、后台启动、安装路径与偏好不变 | 正常退出 0.105 s，后台启动 2.245 s；当前 PID 67562，单一进程；模型配置与检查的偏好均未改变 | 退出/启动见左；复核 0.088 s |
| UI-01a，REQ-002/005/006 | 正式安装主页、侧栏、菜单文字、配置状态、无翻译、只读版本 | **后台读取与主页上半部分截图通过**；4 个导航入口、主页选中、已配置、声流/文件/编辑等菜单；主页版本 0.1.71 (71)，观察到 1 个主窗口 | 后台启动与读取约 2.4 s |
| NAV-01，REQ-001/003 | 状态栏单击、关闭后重开、重复点击不多开，Cmd+,，设置关闭返回 | **阻塞**：原生点击/按键不能保证不抢焦点，未执行 | 未执行 |
| MIC-01c，REQ-010 | 菜单与设置相互切换真实设备、勾选同步 | **阻塞**：同上。枚举和可控后端测试不能替代此项 | 未执行 |
| UI-01b / UI-02，REQ-004/006/008/009 | 设置 → 系统真实版本；统计/历史交互、方向键、空/失败状态、浅深色与窗口缩放 | **阻塞**：同上。主页版本可见不能替代系统页版本验收；组件渲染不能替代原生导航 | 未执行 |

末轮自动脚本串行耗时合计约 24.9 秒，另有正式安装后台启动与读取约 2.4 秒。Core Audio 和麦克风回归记录的是用例内部时间，不含前置编译；交互、首次编译与修正排查不计入此合计。逐项日志和计时 JSON 位于 `evidence-native/`。

## 正式安装截图

UI-01a：最终 `/Applications/VoiceInput.app` 后台启动后的主页上半部分。保存前在内存裁切，排除生产转写正文；没有点击、滚动或改变前台窗口。可见浅灰侧栏、选中主页、白色输入卡片和浅灰今日概览。

![UI-01a - 正式安装主页上半部分](evidence-native/installed-home-final.png)

RENDER-01：下图仅为固定测试数据的 SwiftUI 用量组件渲染，用于检查颜色、排版和 code 展示，不是生产数据或原生交互验收。

![RENDER-01 - 浅色用量组件固定数据](evidence-native/components/light-usage-known.png)

## 构建与安装一致性

- 版本 / 构建：`0.1.71 (71)`；源 Info.plist、发布校验脚本、dist、ZIP 解包、正式安装一致。
- 主程序 SHA-256（三处相同）：`51fbc6c8a65aed8dcf9d7a125c878c1dda86ec6a2f6d6e3529ad18896f88f10e`。
- ZIP：`/Users/panghu/work/voice-input-home-statistics/mac-app/dist/VoiceInput-0.1.71-71.zip`。
- ZIP SHA-256：`0f97a73d9a72880e31c680e6a900ce69614c92fee9cbe958ba41fc44228657a3`。
- dist：`/Users/panghu/work/voice-input-home-statistics/mac-app/dist/VoiceInput-0.1.71-71.noindex/VoiceInput.app`。
- 全新解包：`/Users/panghu/work/voice-input-home-statistics/mac-app/dist/VoiceInput-0.1.71-final-r9h48f39.noindex/VoiceInput.app`。
- 原 0.1.70 恢复副本：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.70-70-20261105-003048.app`。
- 第一轮 0.1.71 恢复副本：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.71-first-pass-20261105-003441.app`。最终包修正浅色卡片层次；第一轮 hash 仅供过程追踪，不是本次交付 hash。
- Spotlight 查找 `com.panghu.voiceinput` 仅返回 `/Applications/VoiceInput.app`。当前构建、解包、恢复副本均位于 `.noindex` 路径，没有需要删除的旧索引副本。

## 命令与证据

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
zsh mac-app/scripts/test-microphone-devices.sh
zsh mac-app/scripts/test-microphone-settings.sh
zsh mac-app/scripts/test-concise-settings.sh
zsh mac-app/scripts/test-signing-policy.sh
zsh mac-app/scripts/build-app.sh
zsh mac-app/scripts/verify-release-app.sh <dist-or-unpacked-or-installed-app>
zsh mac-app/scripts/render-model-usage.sh docs/changes/typeless-settings-separated/evidence-native/components
```

打包使用 `/usr/bin/ditto -c -k --keepParent`；ZIP 用 Python zipfile.testzip 检查，再用 ditto 解包到新建目录并执行同一验证脚本。安装采用先复制并验证临时包、SIGTERM 等待旧进程正常退出、旧包移动到可恢复目录、原子替换正式路径。后台启动使用 CUA getApp，读取实际 AX 和窗口截图。过程命令退出状态分别记录于 `release-*.json` 与日志。偏好仅比较摘要，设备测试不记录 UID、名称或音频，所有保存图片均无转写正文。

## 异常、清理与待验收

- 新增测试初次编译因缺少新契约失败，随后实现并通过。两次中间构建分别发现图表表达式过于复杂和初始化阶段提前读取 self；拆出日柱组件、用局部变量初始化后修复。最终 Release 通过。
- 正式安装首轮截图发现侧栏/卡片与背景对比不足，已补充浅灰层次和边框，重新构建、打包、安装和后台读取。初轮窗口计数误包含 AX 的焦点重复说明；最终按窗口行匹配得到 1 个主窗口。
- 图像依赖导入失败后使用本机 Pillow 仅在内存裁切 CUA 已取得的截图。没有保存未经裁切的截图。报告附件复核时，CLI Python 无 Pillow，改用系统 sips 验证图片尺寸，并保留前面的实际查看结果。
- 测试临时数据和 UserDefaults suite 自动清理；真实麦克风测试未改变系统默认设备、未录音；安装前后模型配置以及模式、外观、历史开关、词典等偏好摘要一致。无测试用量写入生产统计。
- 后续需要补齐 NAV-01、MIC-01c、UI-01b/UI-02 的真实交互验收，尤其是系统页版本与关闭设置返回原页面。工具没有保证原生点击/滚动/按键在后台执行，因此遵守后台操作要求，未尝试前台交互。
- 仓库 AGENTS.md 要求“只有本次修复要求的全部测试、真实集成验收和下述发布门禁均通过后，才可以推送”。上述必需 UI 尚未验证，因此保留当前分支和改动，**未 commit、push 或创建 PR**；不宣称整体验收完成。
