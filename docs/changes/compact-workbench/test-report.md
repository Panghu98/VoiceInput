---
change_id: compact-workbench
status: 已安装，真实界面待验收
updated_at: 2026-11-08
---

# 紧凑工作台 0.1.77 验证报告

实现与打包安装已交付。当前不能判定全部验收完成：Mac 在发布后已锁屏，Computer Use 返回无法读取界面；工具也未承诺原生点击、输入、滚动不会影响前台，因此没有执行这些动作，没有强制重启旧实例。UI-01–08 的真实窗口交互保留待验收，不推送分支或创建 PR。

## 环境与范围

- 代码：`/Users/panghu/work/voice-input-compact-workbench`，`codex/feat-compact-workbench`，基线 `84f2a75`，对应发布前已安装的 0.1.76。main 的应用代码仍是旧版，未改写 main 或其他工作区。
- 系统：macOS 27.0.1，构建 26A434，arm64；Apple Swift 6.3.3；最低部署 macOS 14。
- 输入方案：用户提供的本地 v4 交互重构报告及原型。主窗口默认/最小内容尺寸 900×500，设置 740×442；高级配置、长内容和异常允许滚动，不能以隐藏内容达到一屏。
- 实现范围：紧凑主页、统计、词典快添与搜索、历史模式筛选和原声摘要、设置分组与模型横排。真实模式保持原声和轻量改写。翻译与模拟更新服务未加入生产。
- 外部依赖清单及数据清理要求见 [test.md](test.md)。全部自动测试使用合成数据、临时文件及测试 UserDefaults suite，没有读取或发送生产密钥、录音或历史正文。

## 需求、任务与结果

| 需求 | 任务 | 用例 | 结果与实际输出 |
| --- | --- | --- | --- |
| REQ-001 | SHARED-01 / FE-01 | UI-01/07 | 主窗口与设置尺寸已实现，构建通过；原生离屏图检查通过。真实窗口恢复尺寸、导航与键盘待验收。 |
| REQ-002 | FE-01 | UI-01 / INT-02 | 指标、等高控制、原声摘要、长内容及版本完整；设备信息沿用真实模型。真实 CoreAudio 枚举返回 0 个设备，空设备与默认设备不被修改的检查通过，有设备时的同步仍未覆盖。 |
| REQ-003 | FE-01 | UI-02 | 106 pt 图表、模型 code、当日总数与日期明细可见；三个月数据计算沿用通过的核心测试。点击、方向键、Home/End 待验收。 |
| REQ-004 | FE-02 / TEST-01 | UT-304 / UI-03 | 临时真实偏好写入与重载、去空白、重复拒绝通过；双列、建议词、空态和长词渲染通过。回车、菜单聚焦、删除和建议按钮点击待验收。 |
| REQ-005 | SHARED-02 / FE-02 / TEST-01 | UT-301–304 / UI-04 | 新记录模式往返、旧记录兼容、组合搜索与真实历史文件追加通过；旧记录不猜模式。复制、展开及筛选点击待验收。 |
| REQ-006 | FE-03 | UI-05/07 | 模型 code 与 Key 横排、完整 Base URL、顶部保存验证及常驻导入导出渲染通过。高级展开、真实输入、保存/连接、导入导出弹窗待验收。 |
| REQ-007 | FE-03 | UI-06 | 系统两组、权限、历史开关、手动粘贴、版本和关于诊断入口离屏可见。权限改变、登录项、偏好操作待验收。 |
| REQ-008 | INT-01/02 | REL-01 / UI-08 | Release、稳定签名、ZIP、安装与哈希一致性通过。真实安装包设置 → 系统版本验收阻塞，未用离屏图代替。 |

## 自动验证

基线：511 通过、0 失败，约 21.67 秒。新增测试先出现预期失败，缺少模式字段与筛选类型，约 3.47 秒，退出 1；实现后共 523 通过、0 失败，新增 12 项。最终打包后再次执行核心测试，1.825 秒，退出 0。

新测试输入包含缺少模式字段的旧 JSON、文字相同的改写记录、改写回退、中文/英文/空白关键词、重复词条。预期与实际一致：旧记录保留在全部；显式模式不受当前设置或前后文字是否相同影响；真实临时文件重载保留内容和模式，文件权限 0600；测试临时目录和 suite 由 defer 清理。

| 检查 | 命令 | 耗时 | 退出 |
| --- | --- | --- | --- |
| Release 构建 | `zsh mac-app/scripts/build-app.sh` | 12.649 秒 | 0 |
| core-after-package | `swift run --package-path mac-app VoiceInputCoreTests` | 1.825 秒 | 0 |
| concise-settings | `zsh mac-app/scripts/test-concise-settings.sh` | 0.021 秒 | 0 |
| signing-policy | `zsh mac-app/scripts/test-signing-policy.sh` | 0.052 秒 | 0 |
| verify-dist-delivery | `zsh mac-app/scripts/verify-release-app.sh /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app` | 0.088 秒 | 0 |
| zip-create | `/usr/bin/ditto -c -k --sequesterRsrc --keepParent /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.77-77-macOS.zip` | 0.103 秒 | 0 |
| zip-integrity | `/usr/bin/unzip -t /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.77-77-macOS.zip` | 0.030 秒 | 0 |
| zip-extract | `/usr/bin/ditto -x -k /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.77-77-macOS.zip /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-0.1.77-verify-sxwuc1he` | 0.010 秒 | 0 |
| verify-unpacked | `zsh mac-app/scripts/verify-release-app.sh /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-0.1.77-verify-sxwuc1he/VoiceInput.app` | 0.088 秒 | 0 |
| stage-install | `/usr/bin/ditto /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput.app /Applications/.VoiceInput-install-0.1.77-20261108-180027.noindex/VoiceInput.app` | 0.004 秒 | 0 |
| verify-staged | `zsh mac-app/scripts/verify-release-app.sh /Applications/.VoiceInput-install-0.1.77-20261108-180027.noindex/VoiceInput.app` | 0.098 秒 | 0 |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0.085 秒 | 0 |

最终主要检查及发布命令累计 15.053 秒；不含编写、人工审阅、早期构建和离屏编译。各日志及机器可读结果保存在 evidence。最终离屏命令 `mac-app/scripts/render-compact-workbench.sh docs/changes/compact-workbench/evidence/rendered` 约 181.07 秒，退出 0，生成 23 张图。离屏计时取日志创建与最后修改时间差，只表示该次编译加渲染的近似墙钟耗时。

真实边界 `mac-app/scripts/test-microphone-devices.sh` 退出 0，枚举内部耗时 0.034 秒。当前测试进程可见输入设备为 0，未开始采音；不能据此声称实体麦克风、拔插或手动选设备通过。

## 渲染发现与修正

第一次离屏图显示模型输入行被拉高，主页两张控制卡不等高，且横向选日明细高度不足。已限定原生输入行高度、保留 API Key 标签宽度、让双卡按内容等高，并给单行明细明确高度。最终浅色和深色模型页、主页、统计、词典、历史、录音、系统和关于的常规内容完整可见。额外检查长结果、长词以及空主页、空统计、空词典、空历史。

离屏图使用生产视图、隔离 store 和合成数据，在内存中生成，没有创建 NSWindow、注册全局快捷键、录音或请求云端。权限文字来自测试进程的只读系统状态，不能代表安装包权限验收。渲染程序嵌入本次 Info.plist，所以图中 0.1.77 (77) 不构成真实安装窗口版本证据。离屏 NSScrollView 的 document frame 会返回 0，`layout.json` 已明确标记该滚动几何不可靠，不把这些数值当作零溢出的证明。

![UI-01 - 主页离屏布局与等高控制卡](evidence/rendered/light-home.png)

![UI-02 - 统计完整模型 code 与日期明细离屏检查](evidence/rendered/light-statistics.png)

![UI-03 - 双列词典和快添入口离屏检查](evidence/rendered/light-dictionary.png)

![UI-04 - 历史模式与原声对照离屏检查](evidence/rendered/light-history.png)

![UI-05 - 模型横排字段与顶部动作离屏检查](evidence/rendered/light-settings-models.png)

![UI-06 - 系统权限与版本离屏检查](evidence/rendered/light-settings-system.png)

![UI-05 - 深色模型页离屏检查](evidence/rendered/dark-settings-models.png)

![UI-01 - 长结果折叠态与展开入口离屏检查](evidence/rendered/long-home.png)

所有图片仅含合成文本、公开服务地址及测试密钥的安全圆点，不含生产正文或真实 Key。完整图集在 [交付报告](acceptance-report.html)。

## 版本与安装一致性

- Info.plist、验证脚本期望值、dist、ZIP 解包副本及 Applications 元数据：0.1.77 (77)。
- ZIP：`/Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.77-77-macOS.zip`，完整性和解包后发布验证通过。
- 安装：`/Applications/VoiceInput.app`。预先验证暂存副本，然后替换原应用。没有修改生产配置或偏好；没有终止旧进程，也没有主动打开新窗口。
- 回退包：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.76-76-20261108-180027.app`。
- dist、ZIP、Applications 主二进制 SHA-256 均为 `1c6ef83dfdc9209e7d1d94cd819c660ac47b5edb02ebfdc355cf20f52fc3aaa8`。
- 解包临时目录和安装暂存目录已清理。保留发布包、回退包、测试报告和证据。

## 失败、限制与下一步

1. 新测试初始编译失败属于预期缺失行为，最终通过。离屏脚本首次缺少日期参数，补齐后生成成功。文案脚本无执行位，改为 `zsh` 执行后通过。
2. 初始只读 Computer Use 看到旧版主页及版本 0.1.76 (76)。发布后的只读检查返回 Mac 已锁屏，无法读取。原生点击/输入/滚动没有后台保证，全部跳过。没有保存含生产历史的界面截图。
3. 实际 UI-01–08 的交互及 UI-08 安装版本页仍阻塞。解锁后正常重开声流，再检查设置 → 系统的 0.1.77 (77)、键盘、模型弹窗和各按钮。用户调整过的窗口可能恢复系统记忆尺寸；900×500 是默认及最小内容尺寸。
4. 本轮没有发起真实云端识别、改写或验证连接请求，未更改其协议和实现。音频采集、全局快捷键、跨应用输入没有重新执行端到端验收。
5. 保留本地功能分支，不把构建、核心测试或离屏图冒充真实 UI 通过。


## 2026-11-08 18:12 重新安装与替换

用户明确要求安装并替换。重新从同一 0.1.77 (77) ZIP 解包，先验证暂存包，再将现有应用移入备份并安装验证后的副本。本次没有源代码、配置或版本变化，没有重新构建；以下为本次实际执行结果。

输入：`/Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.77-77-macOS.zip`。预期：安装副本版本为 0.1.77 (77)，稳定签名有效，主程序与发布目录相同。实际：全部符合，安装位置为 `/Applications/VoiceInput.app`，SHA-256 为 `1c6ef83dfdc9209e7d1d94cd819c660ac47b5edb02ebfdc355cf20f52fc3aaa8`。当前进程保持运行，没有抢占前台或强制重启。

| 检查 | 命令 | 耗时 | 退出 |
| --- | --- | --- | --- |
| zip-integrity | `/usr/bin/unzip -t /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.77-77-macOS.zip` | 0.029 秒 | 0 |
| extract | `/usr/bin/ditto -x -k /Users/panghu/work/voice-input-compact-workbench/mac-app/dist/VoiceInput-0.1.77-77-macOS.zip /Applications/.VoiceInput-reinstall-5pb_krqs.noindex` | 0.012 秒 | 0 |
| verify-staged | `zsh mac-app/scripts/verify-release-app.sh /Applications/.VoiceInput-reinstall-5pb_krqs.noindex/VoiceInput.app` | 0.098 秒 | 0 |
| verify-installed | `zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 0.090 秒 | 0 |

本次总耗时 0.239 秒。原应用保存在 `/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.77-77-before-reinstall-20261108-181258.app`，先前的 0.1.76 回退包仍保留。机器可读结果见 [重新安装记录](evidence/reinstall-20261108-181258.json)。

首个批量命令因包含递归清理临时目录，被自动保护在执行前拒绝，未造成文件变更。后续改为保留暂存目录，不执行删除，安装与验证成功。保留目录为 `/Applications/.VoiceInput-reinstall-5pb_krqs.noindex`；其中为发布验证的临时图标资料，无生产密钥、音频或历史。

真实界面操作、运行中的版本页仍未验证。正常退出并重新打开声流后加载新版；本次没有将文件替换成功等同于真实 UI 验收通过。
