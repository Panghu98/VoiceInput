# 窗口宽高比例调整验证报告

验证开始于 2026-11-13，真实界面验收完成于 2026-11-14。正式运行版本为 0.1.80 (80)。本轮布局与交互 UI-02 已通过，实际截图和操作结果见文末。真实录音、手动拖动尺寸后重启未执行。

## 改动与环境

上一轮主窗口 810×500、设置面板 740×442，增加组件间距后，可用高度仍不足。本轮宽度保持，主窗口增加到 **810×630**，设置增加到 **740×560**，宽高比分别为 1.29:1 和 1.32:1。主窗口高度增加 26%，设置高度增加约 27%。

图表绘图区从 140 增到 180 pt，Y 轴共用该高度。统计卡片延续分行标题和数值。录音页普通行从 34 增到 40 pt，带说明行从 44 增到 50 pt，分组间距 20 pt，卡片横向内边距 14、纵向 12 pt。具体约定见 [test.md](test.md)。

升级尺寸使用新的迁移标记，已使用上一版 810×500 的安装也会更新一次；之后保留用户手动调整。未修改录音、模型、快捷键、历史和统计计算逻辑。

本话题继续在 `/Users/panghu/work/voice-input-compact-workbench` 的 `codex/feat-compact-workbench` 中迭代既有界面设计，没有切换或覆盖其他工作区的改动。环境为 macOS 27.0.1 / 26A434 / arm64，Swift 6.3.3。签名为 VoiceInput Local Code Signing。使用已确认的本机测试环境与随机 QA suite，没有新增云端端点、账号或环境变量。

## 验证结果

| 用例 | 结果 | 输入、预期与实际输出 |
| --- | --- | --- |
| INT-01 | 通过，13 项 | 隐藏 NSWindow 从 810×500 更新为 810×630；旧黄金比例标记不妨碍新迁移；保持左上位置，新标记在随机 QA UserDefaults 中持久化。后续 960×620 手动尺寸保留；欢迎页延后迁移；窗口始终不可见、非 key，应用未激活，前台应用未变化。 |
| UI-01 | 离屏布局通过，真实 UI 不在该结果内 | 25 张生产视图图片成功完整解码并通过 2× 尺寸校验。检查浅色/深色统计和录音页、零用量统计、主页、模型页和系统页。最终图中统计说明有底部留白，录音页波形灵敏度完整显示；没有遮挡或缩小字号。 |
| REL-01 | 通过 | 最终核心测试 523 通过、0 失败；签名策略、Release、dist / 解包 / 安装发布验证、ZIP 完整性通过；三个主二进制 SHA-256 一致。 |
| UI-02 | 通过，本轮实际界面 | 用户进一步授权自动重启验收后，退出 0.1.79 并启动正式安装 0.1.80。统计布局、选日、键盘、ASR/LLM 切换、展开说明滚动、录音设置末尾控件、系统版本和 Esc 返回均已真实操作并留图。录音页常规内容无需滚动；未把它记为溢出滚动测试。 |

初次 810×610 渲染中，统计说明虽然可见但仍贴近底边，随后将高度增加到 630，并重新执行窗口测试、核心测试、Release 和渲染。最终产物只使用第二轮构建。没有命令失败；首轮图的不足已通过最后一轮布局调整处理。

## 命令、耗时与退出状态

| 检查 | 命令 | 耗时 | 退出 |
| --- | --- | --- | --- |
| compile-window-test | `swiftc -parse-as-library -swift-version 5 mac-app/Sources/VoiceInput/WorkbenchLayout.swift mac-app/Sources/VoiceInput/MainWindowSizeMigration.swift mac-app/scripts/test-main-window-size.swift -o mac-app/.build/test-main-window-size` | 1.081 秒 | 0 |
| window-test | `mac-app/.build/test-main-window-size` | 1.042 秒 | 0 |
| core | `swift run --package-path mac-app VoiceInputCoreTests` | 1.225 秒 | 0 |
| release-build | `zsh mac-app/scripts/build-app.sh` | 14.729 秒 | 0 |
| render | `zsh mac-app/scripts/render-compact-workbench.sh /Users/panghu/work/voice-input-compact-workbench/docs/changes/balanced-window-proportions/evidence/rendered` | 17.412 秒 | 0 |
| compile-window-test-final | `swiftc -parse-as-library -swift-version 5 mac-app/Sources/VoiceInput/WorkbenchLayout.swift mac-app/Sources/VoiceInput/MainWindowSizeMigration.swift mac-app/scripts/test-main-window-size.swift -o mac-app/.build/test-main-window-size` | 0.721 秒 | 0 |
| window-test-final | `mac-app/.build/test-main-window-size` | 3.117 秒 | 0 |
| core-final | `swift run --package-path mac-app VoiceInputCoreTests` | 0.934 秒 | 0 |
| release-build-final | `zsh mac-app/scripts/build-app.sh` | 13.534 秒 | 0 |
| render-final | `zsh mac-app/scripts/render-compact-workbench.sh /Users/panghu/work/voice-input-compact-workbench/docs/changes/balanced-window-proportions/evidence/rendered` | 16.633 秒 | 0 |
| signing-policy | `zsh mac-app/scripts/test-signing-policy.sh` | 0.067 秒 | 0 |
| verify-dist | `zsh mac-app/scripts/verify-release-app.sh /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app` | 0.116 秒 | 0 |
| zip-create | `/usr/bin/ditto -c -k --sequesterRsrc --keepParent /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.80-80-macOS.zip` | 0.116 秒 | 0 |
| zip-integrity | `/usr/bin/unzip -t /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.80-80-macOS.zip` | 0.033 秒 | 0 |
| zip-extract | `/usr/bin/ditto -x -k /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.80-80-macOS.zip /Applications/.VoiceInput-install-0.1.80-15cs_s69.noindex` | 0.013 秒 | 0 |
| verify-unpacked | `zsh mac-app/scripts/verify-release-app.sh /Applications/.VoiceInput-install-0.1.80-15cs_s69.noindex/VoiceInput.app` | 0.107 秒 | 0 |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0.108 秒 | 0 |
| core-after-package | `swift run --package-path mac-app VoiceInputCoreTests` | 0.927 秒 | 0 |
| image-check | `swift /Users/panghu/work/voice-input-compact-workbench/mac-app/.build/check-balanced-images.swift /Users/panghu/work/voice-input-compact-workbench/docs/changes/balanced-window-proportions/evidence/rendered` | 0.671 秒 | 0 |
| unregister-dist | `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app` | 0.008 秒 | 0 |
| unregister-backup | `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u /Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.79-79-20261113-235819.app` | 0.008 秒 | 0 |
| register-installed | `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/VoiceInput.app` | 0.016 秒 | 0 |

以上记录累计 72.618 秒，不含源码编辑、图片审阅、文件替换和文档整理。每项完整输出位于同名 `evidence/*.log`，机器记录见 [checks.json](evidence/checks.json)。该构建检查批次未执行真实 UI，11 月 14 日的实际操作与耗时另记于文末。

## 布局证据

以下全部是使用本轮生产视图、合成历史和用量生成的离屏图片，没有创建可见窗口，没有真实录音或模型请求。设备初始状态和权限提示不作为真实硬件验收；系统页里的版本来自本次嵌入的 Info.plist，不替代正式安装运行版本检查。`layout.json` 继续标记 `scrollGeometryReliable: false`。

![UI-01 - 810×630 统计页，图表与明细完整且底部留白](evidence/rendered/light-statistics.png)

![UI-01 - 740×560 录音设置，最后一行完整显示](evidence/rendered/light-settings-input.png)

![UI-01 - 深色统计页](evidence/rendered/dark-statistics.png)

![UI-01 - 深色录音设置](evidence/rendered/dark-settings-input.png)

![UI-01 - 零用量统计页](evidence/rendered/empty-statistics.png)

本节图片均为合成数据，已检查存在、可渲染。下方另附 11 月 14 日正式安装的 Computer Use 实际截图，两类证据分别记录。

## 安装一致性与清理

- Info.plist、发布验证脚本、ZIP 文件名和安装副本都是 0.1.80 (80)。
- 发布包：`/Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.80-80-macOS.zip`。
- 正式安装：`/Applications/VoiceInput.app`。由校验通过的 ZIP 解包副本替换，没有重启运行中的应用。
- dist、解包及安装主二进制 SHA-256：`96827f9721ebbd9915b6c667f101b86c8839a326ecbee8e58ec0e784b47ff0b7`。
- 旧版安装可恢复副本：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.79-79-20261113-235819.app`。
- 当前发布 app 保留在 `/Users/panghu/work/voice-input-compact-workbench/mac-app/dist/.release-apps.noindex/VoiceInput-0.1.80-80.app`，原 `mac-app/dist/VoiceInput.app` 通过符号链接仍可访问同一构建。发布 ZIP 保留。
- Spotlight Bundle ID 查询只有 `/Applications/VoiceInput.app`；LaunchServices 的 `com.panghu.voiceinput` 同样解析到正式安装。只更新应用注册信息，没有重启 Dock 或激活窗口。见 [application-index.json](evidence/application-index.json)。
- 隐藏窗口测试的随机偏好已清理；渲染脚本清理其临时数据与编译程序。发布验证暂存目录 `/Applications/.VoiceInput-install-0.1.80-15cs_s69.noindex` 保留，不含生产数据。
- 构建安装阶段没有修改生产配置或重启声流；11 月 14 日按后续明确授权正常退出重开，完成实际界面验收。没有提交、推送或创建 PR。

## 未覆盖项

正式安装的本轮布局和交互验收已在后续授权下完成。真实录音、Fn 硬件检测、权限变更和云端请求未执行。手动拖动窗口尺寸后再重启没有执行，此行为仍只有此前 13 项隐藏窗口集成测试证据，不宣称真实安装的拖动保留行为已验证。

[查看新旧比例与页面预览](preview.html) · [真实 UI 状态](evidence/native-ui-status.json)


## 2026-11-14 后台重启与验收尝试（历史记录）

用户要求助手自行重启并验证。Computer Use 文档已重新读取，并通过 `cua.listApps({emit:false})` 确认声流在运行，再通过 `cua.getApp('/Applications/VoiceInput.app')` 读取窗口。清单读取耗时 0.099 秒、窗口读取 0.156 秒，均成功，合计 0.255 秒。实际结果为主页、版本 0.1.79 (79)，与期望验收的 0.1.80 不同。

同时只读复核了 `/Applications/VoiceInput.app` 和 dist 的 Info.plist 及主二进制 SHA-256，两处均为 0.1.80 (80)，主二进制仍为 `96827f9721ebbd9915b6c667f101b86c8839a326ecbee8e58ec0e784b47ff0b7`。该检查只证明磁盘副本，不代表旧进程已更新。

工具文档明确 `getApp` 能在应用未运行时后台启动，但没有后台退出接口，也没有保证原生点击和键盘动作不会抢占焦点。助手说明此限制后，用户选择“继续保持后台”。因此没有发送退出快捷键、点击、滚动、终止进程或启动新实例；没有变更应用配置，也没有重建或递增版本。

没有保存主页截图，因为页面含近期输入；报告和机器记录只保留版本与页面类型，不复制输入正文。没有进行目标页面交互，相关用例耗时和退出状态不适用。无需还原应用状态。当前阻塞是后台操作能力，而非 Computer Use 完全不可用。最新机器记录见 [native-ui-status.json](evidence/native-ui-status.json)。


## 2026-11-14 正式安装重启与实际界面验收

用户在前述限制说明之后进一步明确要求“自动进行重启验收，这一项不需要确认”。本次按该任务授权执行声流退出、启动、点击和键盘操作，不将其扩展成其他任务的前台操作许可。当前轮没有修改生产代码，没有重建或递增版本。

### 结果和证据范围

先确认旧应用处于可开始输入的空闲状态。执行退出快捷键后，Computer Use 应用清单确认声流未运行，再通过 `/Applications/VoiceInput.app` 启动。进程从 78620 变为 39769，实际可执行路径为 `/Applications/VoiceInput.app/Contents/MacOS/VoiceInput`。首页和设置 → 系统都显示 0.1.80 (80)。

本轮 UI-02 的 7 个检查点通过，保存 7 张真实 JPEG。统计截图为 1620×1324 像素，包含系统标题栏；设置截图为 1480×1120 像素。截图像素尺寸与配置的内容区点数分别记录，不把原生标题栏算进内容区高度。实际画面中统计卡片、图表、明细、折叠说明和录音页末尾设置均完整可见，没有发现重叠或裁切。

| 检查点 | 操作 | 实际结果 | 相关工具调用耗时 |
| --- | --- | --- | --- |
| UI-02.1 | 读取运行版本，退出旧应用，清单确认未运行，再从正式安装路径启动 | 0.1.79退出；新窗口显示0.1.80；进程78620变为39769 | 7.415 秒 |
| UI-02.2 | 打开统计页并截图 | 统计卡片、图表、明细和折叠说明均完整可见 | 0.727 秒 |
| UI-02.3 | 选日、键盘焦点、Left/Right/Home/End和ASR切换 | 点击选择11月13日，Left到11月12日，Home到8月15日，End到11月14日；Right返回11月14日；ASR统计切换成功 | 6.449 秒 |
| UI-02.4 | 展开统计说明并滚动到底 | 滚动条值为1，说明末句可见 | 1.517 秒 |
| UI-02.5 | 恢复统计视图、打开录音设置、尝试滚动并打开末尾控件 | 末尾波形灵敏度完整显示；常规页面无溢出，滚动不移动；菜单低/标准/高可打开 | 4.924 秒 |
| UI-02.6 | 取消菜单、验证Tab焦点和设置值，读取系统版本页 | 灵敏度仍为标准，提示音仍开启；Tab焦点可达开关；系统页显示0.1.80 (80) | 2.675 秒 |
| UI-02.7 | Esc关闭设置并返回统计页 | 设置关闭，回到统计页，LLM和今日选日保留 | 0.894 秒 |

相关 Computer Use 调用合计约 24.601 秒；从首次读取到最后截图的总流程为 457.258 秒，包含页面审阅、定位调整和工作间隔。每个步骤没有 shell 退出码，以返回界面状态作为结果。操作及摘要见 [operations.json](evidence/computer-use-2026-11-14/operations.json) 与 [native-session.json](evidence/computer-use-2026-11-14/native-session.json)。

第一次选日后直接按方向键没有改变日期，因为图表还没有键盘焦点。使用窗口 Raise 和 Tab 将焦点移到图表后，Left、Right、Home 和 End 均按预期改变选日。展开统计说明后，滚动区域的 AX 文字从名称形式变为带 ID 的形式，首次字符串定位因此失败；重新读取当前树后完成滚动，滚动条为 1，说明末句可见。这两次是测试过程调整，没有修改生产代码。

录音设置常规状态下所有内容已经放得下，所以向下滚动不移动页面，界面没有滚动条。该结果证明最后一行在默认视口即可到达，不等同于测试了超长内容的溢出滚动。波形灵敏度菜单实际打开并取消，仍为“标准”；输入完成提示音保持开启，模型、录音及快捷键配置未修改。

### 实际截图

以下来自真实正式安装窗口，仅保存统计、录音设置和系统页。未保存包含近期输入的主页或模型密钥页。

![UI-02.2 - 正式安装的统计默认布局](evidence/computer-use-2026-11-14/statistics-default.jpg)

![UI-02.3 - ASR 时长切换与图表键盘焦点](evidence/computer-use-2026-11-14/statistics-asr.jpg)

![UI-02.4 - 展开说明后滚动到底，说明末句可见](evidence/computer-use-2026-11-14/statistics-expanded-scrolled.jpg)

![UI-02.5 - 正式录音设置，波形灵敏度完整可见](evidence/computer-use-2026-11-14/settings-input-default.jpg)

![UI-02.5 - 波形灵敏度菜单可以打开，取消后保持标准](evidence/computer-use-2026-11-14/settings-input-sensitivity-menu.jpg)

![UI-02.6 - 设置系统页显示0.1.80 (80)](evidence/computer-use-2026-11-14/settings-system-version.jpg)

![UI-02.7 - Esc关闭设置后返回统计页](evidence/computer-use-2026-11-14/statistics-return.jpg)

### 安装复核、清理与边界

| 检查 | 命令 | 耗时 | 退出 |
| --- | --- | --- | --- |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0.152 秒 | 0 |
| zip-integrity | `/usr/bin/unzip -t /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.80-80-macOS.zip` | 0.042 秒 | 0 |

安装与 dist 的版本、构建号及主二进制 SHA-256 再次一致，哈希仍为 `96827f9721ebbd9915b6c667f101b86c8839a326ecbee8e58ec0e784b47ff0b7`。ZIP 文件名与系统页版本一致。没有重新构建或重复执行与本次只读/交互验收无关的核心测试。7 张 JPEG 通过 ImageIO 完整解码，检查耗时 0.049 秒，退出 0，见 [image-check.json](evidence/computer-use-2026-11-14/image-check.json)。

当前应用显示“未检测到可用麦克风”，检测按钮禁用；系统页显示麦克风权限已允许。本次没有测试真实录音，也不判断设备不可用的原因。没有变更权限、模型、快捷键或录音偏好。结束时已收起统计说明、恢复 LLM / 今日选日并关闭设置，留在统计页。

手动拖动窗口后再次重启、真实麦克风和云端链路仍不在本次通过结果内。

[查看实际验收截图与结果](acceptance.html)

截图交付校验发现 Computer Use 返回的原始字节实际为 JPEG，最初保存的扩展名误写为 PNG。已将 7 个文件名和 HTML MIME 改为 JPEG，并修正报告链接；图片原始字节与 SHA-256 保持不变，没有编辑截图内容。
