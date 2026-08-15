---
change_id: accessibility-permission-restart
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
  - REQ-005
status: 完成
updated_at: 2026-08-16
---

# 辅助功能授权完成后的重启提示测试报告

## 1. 最终结论

功能与发布门禁全部通过。正式安装包在真实 macOS Accessibility TCC 从未授权变为已授权后，会显示一次“辅助功能权限已开启”确认框；用户可以立即重启或稍后处理。选择稍后后，“系统”和“录音与输入”均保留“立即重启”入口；`Escape` 等价于稍后。真实一键重启会等待旧进程退出，再从同一 `/Applications/VoiceInput.app` 打开新进程。

功能分支独立验收版本为 `0.1.19 (20)`；与豆包 ASR、豆包改写合并后的最终正式版本为 `0.1.20 (21)`。最终整合核心回归 `249 通过，0 失败`；Release 构建、稳定签名、发布验证、ZIP 完整性、正式安装、版本展示以及 `dist`、ZIP、`/Applications` 三份主二进制 SHA-256 一致性全部通过。用户在空白“文本编辑”前台手按物理 `Fn`，确认最终源码构建出现声流录音浮层；随后使用 `Escape` 取消，没有产生新的录音完成、正文、历史或统计记录。

验收过程中发现旧版弹窗未响应 `Escape`，已补充应用内本地按键监视并在最终安装包复测通过。分支随后只快进了 `origin/main` 的文档与仓库规则，没有再修改应用源码；最终 Release 已重新构建、打包、安装并核对版本。

### 1.1 最终整合发布复验

- 日期：2026-08-16；分支：`codex/integrate-doubao-accessibility`。
- `/Applications/VoiceInput.app` 系统页显示辅助功能“可监听 Fn 并写入其他应用”，没有“等待重启”残留；版本为 `0.1.20 (21)`。
- 最终 ZIP：`VoiceInput-0.1.20-arm64-20260816.zip`，SHA-256 `5231909db9c4952c2ab0477f6706acd4d5d111f53f6f260b812e40425de52156`。
- 最终主程序 SHA-256：`1a9c14e66bf25edb6424e3f5aba0251a5f535b645c5a300ad8a9cafa39b30d0f`，`dist`、ZIP 解包件与正式安装包一致。

![UI-064 - 最终整合版本与辅助功能状态](evidence/ui-system-version-0.1.20.png)

## 2. 运行环境

| 项目 | 实际值 |
| --- | --- |
| 日期与时区 | 2026-08-15，Asia/Shanghai |
| 操作系统 | 当前已解锁 macOS 图形会话 |
| 源码工作区 | `/Users/panghu/.codex/worktrees/voice-input-accessibility-restart` |
| 分支 | `codex/feat-accessibility-restart`，基线 `origin/main@f9c689c` |
| 正式安装路径 | `/Applications/VoiceInput.app` |
| Bundle ID | `com.panghu.voiceinput` |
| 最终版本 | `0.1.19 (20)` |
| 签名 | `VoiceInput Local Code Signing`；非 ad-hoc；指定要求不绑定 CDHash |
| ZIP | `mac-app/dist/VoiceInput-0.1.19-arm64-20260815.zip`，`785757` 字节 |

## 3. 外部依赖与配置状态

| 外部依赖 | 环境 / 配置 | 敏感信息处理 | 结果 | 清理 |
| --- | --- | --- | --- | --- |
| macOS Accessibility TCC | 正式安装包，真实关闭后重新开启 | 未保存系统设置中的其他应用列表 | 通过；最终保持已授权 | 已恢复 |
| Touch ID / 系统认证 | 首次关闭权限时由用户接管完成 Touch ID | 未读取、输入或保存认证信息 | 通过 | 无残留 |
| 系统助手与 Launch Services | `/bin/sh` 等待旧 PID，`/usr/bin/open` 打开当前 Bundle | UI 不显示完整用户路径 | 通过；旧进程退出后只保留一个正式实例 | 已完成 |
| 稳定代码签名 | 本机 `VoiceInput Local Code Signing` | 未输出钥匙串内容 | 通过 | 未创建或导出证书 |
| Computer Use | 真实窗口、AX 树和截图 | 未保存主页正文或系统权限列表截图 | UI-060 至 UI-064 通过 | 证据已脱敏检查 |
| 物理键盘 | 用户手按实体 `Fn` | 不记录音频或正文 | 通过；出现声流浮层 | 已用 `Escape` 取消 |
| 云端模型服务 | 本次需求不修改且不调用云端 | 未读取或输出 API Key | 不适用 | 无网络副作用 |

只读脱敏检查发现本机 `model-config.json` 的 ASR 模型值来自尚未合并的豆包 ASR 开发工作树，而稳定 `origin/main` 尚不认识该枚举，因此启动日志记录 `configuration load.failed error_category=DecodingError`。本次没有修改、迁移或删除该配置文件，也没有把未完成的豆包功能混入本分支；该现象不影响 TCC、重启提示和 Fn 全局门禁，但云端模型链路未在本次宣称通过。

## 4. 结果摘要

| 层级 | 通过 | 失败 | 阻塞 | 未覆盖 |
| --- | ---: | ---: | ---: | ---: |
| 单元与核心回归 | 202 | 0 | 0 | 0 |
| Release、ZIP、安装一致性 | 1 | 0 | 0 | 0 |
| 真实 UI / TCC | 5 | 0 | 0 | 0 |

## 5. 单元测试结果

| 用例 | 输入 | 预期与实际 | 结果 |
| --- | --- | --- | --- |
| UT-060 | 初始已授权、仍未授权、`false → true`、重复刷新、撤销后重授 | 只在当前进程真实授权转换时提示一次 | 通过 |
| UT-061 | 提示后稍后、重复刷新、新进程已授权初始化 | 待重启保留、不重复弹框、不跨进程继承 | 通过 |
| UT-062 | 立即重启、重复请求、助手成功 | 先启动助手，阻止重复，成功后才退出旧实例 | 通过 |
| UT-063 | 助手启动失败与重试 | 当前实例不退出，显示失败且可重试 | 通过 |
| UT-064 | 单独 `Fn` 与普通组合快捷键 | 只有单独 `Fn` 显示重启提醒 | 通过 |
| UT-065 | Bundle 版本展示 | 保持 `<短版本> (<构建号>)` | 现有 UT-033 与 UI-064 通过 |

测试先行证据：新增测试首次运行退出状态 `1`，编译器报告 `cannot find 'AccessibilityPermissionRestartCoordinator' in scope`；实现后完整核心回归通过。

| 命令 | 退出状态 | 实际输出 | 最终耗时 |
| --- | ---: | --- | ---: |
| `swift run --package-path mac-app -c release VoiceInputCoreTests` | 0 | `结果：202 通过，0 失败` | `7.9s`，包含最终基线重新编译 |

## 6. 真实 UI 与 TCC 结果

### UI-060 真实授权转换与单次确认框

- 输入：正式 App 的 Accessibility 权限为关闭；快捷键为单独 `Fn`。
- 操作：从声流“系统”页进入系统设置，真实开启 VoiceInput 权限，再回到应用重新检查。
- 预期：先显示“需要辅助功能权限”；授权完成后只出现一次重启确认框，含“立即重启”“稍后”和完整原因。
- 实际：AX 树和截图均符合；重复激活与页面切换没有第二次弹框。
- 结果：通过。

![UI-060 - 未授权入口](evidence/UI-060-accessibility-not-authorized.jpeg)

![UI-060 - 授权完成后的重启确认框](evidence/UI-060-restart-alert.jpeg)

### UI-061 稍后、Escape、恢复入口与最小宽度

- 输入：UI-060 确认框正在显示。
- 操作：使用真实 `Escape`；切换“系统”和“录音与输入”；尝试把窗口缩至小于声明最小宽度。
- 预期：`Escape` 等价于“稍后”；系统页显示“已授权，等待重启”；Fn 页显示说明与“立即重启”；宽度受 `980` 最小值约束，无裁切或横向溢出；AX 标签同时包含状态和操作。
- 实际：初版 `Escape` 未生效，修复后最终安装包复测成功；窗口被限制在约 `982px` 外框宽度，按钮、提示、版本和正文完整；AX 标签正确。
- 结果：通过。

![UI-061 - 系统页待重启入口](evidence/UI-061-system-restart-pending.jpeg)

![UI-061 - 最小宽度下系统页](evidence/UI-061-system-restart-pending-narrow.jpeg)

![UI-061 - Fn 设置页待重启入口](evidence/UI-061-shortcut-restart-pending.jpeg)

### UI-062 同一正式 Bundle 的一键重启

- 输入：正式 App 处于“已授权，等待重启”。
- 最终实测进程：旧 PID `55065`；新 PID `55197`。
- 预期：旧 PID 退出，新 PID 不同；路径严格为 `/Applications/VoiceInput.app`；只保留一个实例；新进程不继承待重启弹框。
- 实际：约 `3.0s` 完成重启；新进程显示“可监听 Fn 并写入其他应用”和 `0.1.19 (20)`；没有重复弹框。
- 结果：通过。

![UI-062 - 同一正式安装包重启后已授权](evidence/UI-062-relaunched-authorized.jpeg)

### UI-063 重启后的物理 Fn 门禁

- 输入：最终源码构建已重启，声流在后台，空白“文本编辑”窗口前台。
- 操作：用户手按一次实体 `Fn`，看到声流录音浮层后回复 `done`；随后向前台文本编辑发送 `Escape` 取消。
- 实际：人工确认人是用户；不是组合键、模拟按键或应用内按钮。空白文稿仍为空；日志没有新增 `recording.finish_requested`、`pipeline input.completed` 或 `daily_statistics record.succeeded`，统计仍停留在测试前的 `349`。
- 结果：通过。物理操作时工具无法同时截取不含 Codex 会话的安全画面，按 `test.md` 记录人工观察与确认人，不伪造截图。

### UI-064 最终安装版本

- 输入：以完整路径打开 `/Applications/VoiceInput.app` 并进入“系统”。
- 实际：AX 树显示“应用版本 0.1.19，构建 20”；截图显示 `0.1.19 (20)` 和正常辅助功能状态。
- 结果：通过。

![UI-064 - 正式安装包版本](evidence/UI-064-installed-version.jpeg)

## 7. Release、ZIP 与安装结果

| 检查 | 命令 / 输入 | 实际输出 | 状态 |
| --- | --- | --- | --- |
| Release 构建 | `./mac-app/scripts/build-app.sh` | `VoiceInput.app`，`3172 KB`，稳定签名 | `8.31s` / 通过 |
| 发布验证 | `./mac-app/scripts/verify-release-app.sh` | 版本、单实例、图标、稳定签名、Info.plist 全部通过 | `1.6s` / 通过 |
| ZIP 生成 | `ditto -c -k --sequesterRsrc --keepParent` | `VoiceInput-0.1.19-arm64-20260815.zip` | 通过 |
| ZIP 完整性 | `unzip -t` | `No errors detected` | 通过 |
| ZIP SHA-256 | `shasum -a 256` | `0c366e1c84e6c668026a07105a78016a265551c145c2e888ad601fbec7d9c13b` | 通过 |
| 安装 | `ditto mac-app/dist/VoiceInput.app /Applications/VoiceInput.app` | 安装为 `0.1.19 (20)` | 退出状态 0 |
| 安装签名 | `codesign --verify --deep --strict` | 无错误 | 通过 |

三份主程序 SHA-256 完全一致：

| 位置 | SHA-256 |
| --- | --- |
| `mac-app/dist/VoiceInput.app` | `4def101e98957d25cc46091dea82a0a6fef40af7b010621f31311c97eda30a88` |
| ZIP 内 `VoiceInput.app` | `4def101e98957d25cc46091dea82a0a6fef40af7b010621f31311c97eda30a88` |
| `/Applications/VoiceInput.app` | `4def101e98957d25cc46091dea82a0a6fef40af7b010621f31311c97eda30a88` |

## 8. 异常、修复与退出状态

- 测试先行首次编译失败：退出状态 `1`，属于预期红灯。
- 初版 `Escape` 语义失败：Computer Use 发送 `Escape` 后弹框仍在。原因是 SwiftUI 模态 Alert 未把按键传给根视图 `onExitCommand`。修复为应用内 `NSEvent` 本地监听，只在重启 Alert 显示且键码为 `53` 时调用稍后逻辑；最终复测通过。
- 首次安装方案中的递归清理被安全钩子在执行前阻止，没有移动或删除文件；后续使用 `ditto` 原位更新，所有哈希重新验证。
- 清理被 JPEG 取代的旧 `UI-064-installed-version.png` 时，直接删除同样被安全钩子阻止；随后按提示把该任务生成文件移动到 `/tmp/voiceinput-ui064-stale-20260815.png` 隔离，仓库证据目录只保留报告实际引用的 JPEG。
- 基线审查发现当前功能分支原先落后于 `origin/main`；已在保留本次工作区变更后快进到 `f9c689c`。该快进只改变仓库规则与文档，随后仍重新构建、打包、安装和核验正式产物。
- 本机模型配置包含尚未合并的豆包 ASR 枚举，稳定主线无法解码；只读脱敏检查没有输出 API Key，文件未修改。该链路明确不属于本次通过范围。

## 9. 清理、约束与未覆盖项

- 最终 VoiceInput 辅助功能权限保持已授权，只保留一个 `/Applications/VoiceInput.app` 正式实例。
- 未删除用户历史、配置、日志或旧 ZIP；未修改原工作区中用户已有的两份未提交文档。
- 未调用云端服务，没有保存音频、转写正文、API Key 或系统权限列表截图。
- 证据图片已逐张检查，不含秘密或主页历史正文。
- 本需求没有剩余阻塞或未覆盖用例；豆包模型配置兼容性属于另一个尚未合并的功能工作树，已单独记录而未混入本分支。
