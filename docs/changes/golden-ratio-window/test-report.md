# 黄金比例主窗口 0.1.78 验证报告

日期：2026-11-10。状态：代码、构建、打包与安装已交付，真实安装窗口验收待完成。

## 改动与环境

主窗口由 900×500 调整为 810×500，宽高比 1.62:1，宽度减少 10%。设置面板维持 740×442。主窗口仍可自由调整。升级后首次进入主页会更新一次之前保存的窗口尺寸，保留左上位置；之后不会覆盖用户手动调整的尺寸。欢迎页、全屏和最小化状态跳过该次迁移。

代码位于 `/Users/panghu/work/voice-input-compact-workbench` 的 `codex/feat-compact-workbench`，继续本话题 0.1.77 的设计迭代。没有变更 main 或其他工作区。环境为 macOS 27.0.1 / 26A434 / arm64，沿用本机 Swift 工具链与稳定签名身份。外部依赖及测试数据约定见 [test.md](test.md)。

默认尺寸不足以覆盖系统记住的旧尺寸，因此在现有窗口读取回调后执行一次尺寸迁移。参考 [Apple 的默认窗口尺寸说明](https://developer.apple.com/documentation/swiftui/scene/defaultsize(width:height:))。实际尺寸行为通过本机 AppKit 测试验证。

## 用例与结果

| 用例 | 结果 | 输入、预期与实际 |
| --- | --- | --- |
| INT-01 | 通过，12 项 | 真实隐藏 NSWindow 从 900×500 更新到 810×500；内容和完整窗口均为 810×500。左上位置保持；写入并重载 QA UserDefaults 后不重复调整。用户改为 960×620 后保留该尺寸；欢迎页保留 980×700，离开欢迎后允许更新。窗口始终不可见、非 key，进程未激活，前台应用未变化。 |
| UI-01 | 离屏部分通过 | 生成 23 张生产视图图片，全部成功解码；主页面均为 1620×1000 像素，即 810×500 pt / 2×。已审阅浅色主页、统计、词典、历史，以及深色主页、长正文、长词与空历史。没有发现缩窄导致的遮挡。 |
| REL-01 | 通过 | 最终核心测试 523 通过、0 失败。Release 构建、dist / ZIP 解包 / 安装副本验证、签名和 ZIP 完整性通过；三个主程序哈希相同。 |
| UI-02 | 阻塞 / 待验收 | 安装前后台只读确认运行中的 0.1.77。未强制重启、点击或拖动应用；无法保证这些原生操作不影响前台。真实安装包 0.1.78 的首次打开、二次打开、拖动、导航和设置 → 系统版本页尚未验收。 |

离屏渲染使用生产视图与隔离合成数据，未创建可见窗口、注册全局快捷键、采音或访问云端。图中的版本来自本次嵌入的 Info.plist，不作为安装窗口版本证据。`layout.json` 标明滚动几何不可靠，不以离屏 scroll frame 的 0 值推断没有溢出。

## 命令与耗时

| 检查 | 命令 | 耗时 | 退出 |
| --- | --- | --- | --- |
| compile-window-test | `swiftc -parse-as-library -swift-version 5 mac-app/Sources/VoiceInput/WorkbenchLayout.swift mac-app/Sources/VoiceInput/MainWindowSizeMigration.swift mac-app/scripts/test-main-window-size.swift -o mac-app/.build/test-main-window-size` | 1.364 秒 | 0 |
| window-test | `mac-app/.build/test-main-window-size` | 1.426 秒 | 0 |
| core | `swift run --package-path mac-app VoiceInputCoreTests` | 1.181 秒 | 0 |
| release-build | `zsh mac-app/scripts/build-app.sh` | 4.330 秒 | 1 |
| release-build-final | `zsh mac-app/scripts/build-app.sh` | 17.250 秒 | 0 |
| render | `zsh mac-app/scripts/render-compact-workbench.sh /Users/panghu/work/voice-input-compact-workbench/docs/changes/golden-ratio-window/evidence/rendered` | 16.361 秒 | 0 |
| verify-dist | `zsh mac-app/scripts/verify-release-app.sh /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app` | 0.116 秒 | 0 |
| zip-create | `/usr/bin/ditto -c -k --sequesterRsrc --keepParent /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.78-78-macOS.zip` | 0.110 秒 | 0 |
| zip-integrity | `/usr/bin/unzip -t /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.78-78-macOS.zip` | 0.032 秒 | 0 |
| zip-extract | `/usr/bin/ditto -x -k /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.78-78-macOS.zip /Applications/.VoiceInput-install-0.1.78-qov5c0dj.noindex` | 0.012 秒 | 0 |
| verify-unpacked | `zsh mac-app/scripts/verify-release-app.sh /Applications/.VoiceInput-install-0.1.78-qov5c0dj.noindex/VoiceInput.app` | 0.102 秒 | 0 |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0.102 秒 | 0 |
| core-after-package | `swift run --package-path mac-app VoiceInputCoreTests` | 0.927 秒 | 0 |

以上记录的检查累计 43.313 秒，不含编写、人工审阅和报告整理。另以 Swift ImageIO 完整解码 23 个 PNG，耗时约 0.165 秒，退出 0。每项命令的标准输出、错误与机器可读结果均保存在 evidence。

初次 Release 构建退出 1：欢迎页状态是计算属性，没有对应的 Published publisher。已改为订阅实际的 `hasCompletedOnboarding`，最终 Release 重新构建通过。未把失败构建打包安装。

## 布局证据

图片仅含合成输入和公开服务地址，不含生产密钥、录音或历史。

![UI-01 - 810×500 浅色主页](evidence/rendered/light-home.png)

![UI-01 - 810×500 统计](evidence/rendered/light-statistics.png)

![UI-01 - 810×500 词典](evidence/rendered/light-dictionary.png)

![UI-01 - 810×500 历史](evidence/rendered/light-history.png)

![UI-01 - 深色主页](evidence/rendered/dark-home.png)

![UI-01 - 长正文折叠与展开入口](evidence/rendered/long-home.png)

## 安装一致性与清理

- Info.plist、发布验证脚本、ZIP 文件名及安装副本均为 0.1.78 (78)。
- 安装位置：`/Applications/VoiceInput.app`。
- ZIP：`/Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.78-78-macOS.zip`。
- dist、ZIP 解包及 Applications 主程序 SHA-256：`1cdb220db0a76c0b941ac2e6b0f9443cd520a090348d0e1e934ae435fe371a06`。
- 原 0.1.77 安装副本保存在 `/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.77-77-20261110-001517.app`。
- 安装前先验证解包副本，再替换应用；没有改写生产配置或强制重启进程。
- 窗口测试的随机 UserDefaults suite 在结束时清理。渲染脚本清理自己的隔离数据和临时构建。
- 发布验证暂存资料保存在 `/Applications/.VoiceInput-install-0.1.78-qov5c0dj.noindex`，仅含验证图标等资料，无生产数据；未执行递归删除。

## 待验收

正常退出并重新打开声流，确认主窗口收窄到 810×500；手动改变尺寸后重开，确认新尺寸保留；在设置 → 系统确认 0.1.78 (78)。本次没有采集生产界面截图，也没有将隐藏窗口测试或离屏图冒充真实安装窗口验收。未推送分支或创建 PR。

[查看尺寸对比与预览](preview.html)
