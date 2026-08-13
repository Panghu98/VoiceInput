---
change_id: settings-information-architecture
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
status: 已通过
updated_at: 2026-08-12
---

# 设置页信息架构重排测试报告

## 1. 结论

设置页信息架构重排已通过全部门禁。正式安装包为 `0.1.13 (14)`：五个设置分类顺序固定；版本与诊断集中在“关于”；“系统与权限”只保留登录项和权限；一级“历史”仍是输入历史；`⌘1` 至 `⌘5` 可直接切换设置分类，且分类切换不会重置未保存草稿。

核心回归为 `159 通过，0 失败`。稳定签名、Release 发布验证、ZIP 完整性、同构建安装和主二进制 SHA-256 一致性均通过。Computer Use 使用 `/Applications/VoiceInput.app` 完成正式 UI 验收，Finder 真实选中了 `voice-input.log`。

## 2. 运行环境

| 项目 | 实际值 |
| --- | --- |
| 日期与时区 | 2026-08-12，Asia/Shanghai |
| 平台 | macOS 14+，Apple Silicon |
| 工作区 | `/Users/panghu/work/voice-input` |
| dist / 安装 / 界面版本 | `0.1.13 (14)` |
| 正式签名身份 | `VoiceInput Local Code Signing` |
| ZIP | `mac-app/dist/VoiceInput-0.1.13-arm64-20260812.zip`，736889 bytes |
| UI 工具 | Computer Use，可用 |
| 云端模型 | 本次未调用 |

## 3. 外部依赖与配置状态

| 依赖 | 配置与状态 | 敏感性 | 结果 | 清理 |
| --- | --- | --- | --- | --- |
| macOS Finder | 当前用户会话；`~/Library/Logs/VoiceInput/voice-input.log` 存在 | 未读取或截图日志正文 | 正式包真实定位通过 | 返回 VoiceInput，日志未修改 |
| macOS Bundle / 代码签名 | 登录钥匙串中的稳定身份；用户在本机终端输入密码后补齐私钥分区列表 | 未记录、读取或输出密码 / 私钥 | dist 与安装包签名均通过严格验证 | 旧安装包与前一构建已保留在废纸篓，可恢复 |
| macOS TCC 与登录项 | 只读观察当前麦克风、辅助功能和开机启动状态 | 无敏感正文 | 正式包呈现真实状态 | 未修改权限或登录项 |
| 模型配置 | 使用现有本地配置渲染；未调用连接验证 | API Key 敏感，界面仅掩码且报告不记录 | 临时草稿未保存，磁盘不含 `example.invalid/unsaved` | 退出 App 丢弃草稿 |

本次不执行云端 API、模型服务或实时录音请求，无待配置的端点、测试账号、数据、配额或清理项。

## 4. 自动化、构建与发布证据

| 项目 | 命令 / 输入 | 预期 | 实际 | 耗时 / 退出 | 结果 |
| --- | --- | --- | --- | --- | --- |
| 现有核心基线 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 既有测试通过 | `156 通过，0 失败` | `4.78s` / `0` | 通过 |
| UT-001 实现前 | 加入分类顺序、标题、默认值断言后运行同一命令 | 只因新类型不存在而失败 | `cannot find 'SettingsPage' in scope` | `1.27s` / `1` | 按预期失败 |
| UT-001 实现后回归 | 同一核心测试命令 | 新契约与既有测试全部通过 | `159 通过，0 失败` | `9.05s` / `0` | 通过 |
| 最终源码新鲜回归 | 同一核心测试命令 | 最终源码全部通过 | `159 通过，0 失败` | `0.66s` / `0` | 通过 |
| 最终 Release App | `./mac-app/scripts/build-app.sh` | 使用稳定身份签名并生成 dist App | `Built: .../dist/VoiceInput.app` | `11.00s` / `0` | 通过 |
| dist 发布验证 | `./mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app` | 版本、图标、稳定签名与 plist 有效 | 五项门禁全部通过 | `0.15s` / `0` | 通过 |
| 签名策略 | `./mac-app/scripts/test-signing-policy.sh` | 身份解析、签名模式和失败保护通过 | `UT-037 ...通过` | `0.08s` / `0` | 通过 |
| ZIP 生成 | `ditto -c -k --sequesterRsrc --keepParent ...` | 生成版本化 ZIP | 736889 bytes | `0.08s` / `0` | 通过 |
| ZIP 完整性 | `unzip -t mac-app/dist/VoiceInput-0.1.13-arm64-20260812.zip` | 无压缩错误 | `No errors detected` | `0.02s` / `0` | 通过 |
| 同构建安装 | `ditto mac-app/dist/VoiceInput.app /Applications/VoiceInput.app` | 安装正式包 | 安装完成 | `0.01s` / `0` | 通过 |
| 安装包发布验证 | `./mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app` | 与 dist 同样通过发布门禁 | 五项门禁全部通过 | `0.14s` / `0` | 通过 |

最终发布门禁自动化累计约 `12.14s`，正式 UI 操作累计约 `6.8s`；不包含用户在可见终端完成钥匙串解锁的等待时间。

### 发布一致性

| 工件 | 版本 | SHA-256 |
| --- | --- | --- |
| `mac-app/dist/VoiceInput.app/Contents/MacOS/VoiceInput` | `0.1.13 (14)` | `7d80ff77641d20f5c003e39b46ea7dea7f15a0eb3b6b697d65e22e589c5d4104` |
| `/Applications/VoiceInput.app/Contents/MacOS/VoiceInput` | `0.1.13 (14)` | `7d80ff77641d20f5c003e39b46ea7dea7f15a0eb3b6b697d65e22e589c5d4104` |
| `mac-app/dist/VoiceInput-0.1.13-arm64-20260812.zip` | 内含同一 App | `72f689bd33d0538c929598f554438c885c7dadbcb2f3e86141a5905d331197f9` |

## 5. 用例结果

### UT-001 设置分类稳定契约

| 项目 | 结果 |
| --- | --- |
| 需求 | REQ-001、REQ-003 |
| 输入 | `SettingsPage.allCases` 与 `SettingsPage.default` |
| 预期 | ID 依次为 `models/input/privacy/system/about`；中文标题完整；默认 `models` |
| 实际 | 三项断言全部通过，最终完整核心回归 `159 通过，0 失败` |
| 约束 | 无外部依赖、无持久化副作用 |
| 状态 | 通过 |

### UI-001 五分类与唯一归属

| 项目 | 结果 |
| --- | --- |
| 需求 | REQ-001、REQ-003 |
| 输入 | `/Applications/VoiceInput.app`；打开“设置”；依次查看五个分类；使用 `⌘1` 与 `⌘5` 切换 |
| 预期 | 固定顺序、清晰选中态、内容唯一归属、窄宽无横向溢出 |
| 实际 | 五分类与选中态可见；快捷键直接切换分类；模型页在当前可用宽度使用上下阶段卡；一级“历史”仍存在 |
| 约束 | API Key 只显示掩码；截图未显示日志、音频、转写或改写正文 |
| 耗时 / 退出 | Computer Use 约 `3.5s` / 成功 |
| 状态 | 通过 |

![UI-001 - 正式安装包的五个设置分类与窄宽模型布局](../../../mac-app/qa/settings-ia-categories-20260812.png)

### UI-002 关于页版本与诊断 Finder 入口

| 项目 | 结果 |
| --- | --- |
| 需求 | REQ-002、REQ-004 |
| 输入 | 使用 `⌘5` 进入“关于”，点击“在 Finder 中显示” |
| 预期 | 页面显示正式版本与诊断；Finder 选中 `voice-input.log` |
| 实际 | 界面显示 `0.1.13 (14)`；诊断说明与路径可见；Finder 真实选中唯一的 `voice-input.log` |
| 约束 | 未打开或截图日志正文；未泄露 API Key、音频或输入正文 |
| 耗时 / 退出 | Computer Use 约 `1.2s` / 成功 |
| 状态 | 通过 |

![UI-002 - 正式安装包的关于页版本与诊断入口](../../../mac-app/qa/settings-ia-about-diagnostics-20260812.png)

### UI-003 系统归类、状态连续性与键盘路径

| 项目 | 结果 |
| --- | --- |
| 需求 | REQ-002、REQ-003、REQ-004 |
| 输入 | 使用 `⌘1…⌘5` 切换；把 ASR Base URL 草稿临时改为 `https://example.invalid/unsaved`；切换后返回；查看“系统与权限” |
| 预期 | 键盘能切换分类；草稿保留；系统页只展示登录项与权限；退出不保存 |
| 实际 | `⌘5` 从模型切到关于、`⌘1` 返回模型、`⌘4` 进入系统均成功；草稿跨分类保留；系统页无版本或诊断；退出后配置文件不含临时地址 |
| 约束 | 未点击保存、授权或登录项开关；未触发网络；选中按钮具备 `.isSelected` 可访问性特征 |
| 耗时 / 退出 | Computer Use 约 `2.1s`；磁盘检查退出 `0` |
| 状态 | 通过 |

### UI-004 Release 版本与安装一致性

| 项目 | 结果 |
| --- | --- |
| 需求 | REQ-002、REQ-004 |
| 输入 | 最终 `0.1.13 (14)` Release；dist、ZIP、`/Applications` 和真实界面 |
| 预期 | 构建、签名、发布验证、ZIP、安装、哈希和界面版本全部一致 |
| 实际 | 所有命令退出 `0`；dist 与安装包版本相同、主二进制 SHA-256 相同；正式界面显示 `0.1.13 (14)`，未显示“开发构建” |
| 约束 | 仅使用稳定签名正式包；没有用 ad-hoc 或旧包替代 |
| 耗时 / 退出 | 发布门禁约 `12.14s` / 全部 `0` |
| 状态 | 通过 |

![UI-004 - 正式安装 Bundle 的版本证据](../../../mac-app/qa/settings-ia-release-version-20260812.png)

## 6. 需求覆盖

| 需求 | 任务 | 测试 | 结论 |
| --- | --- | --- | --- |
| REQ-001 | FE-001、FE-002 | UT-001、UI-001 | 通过 |
| REQ-002 | FE-002、INT-001 | UI-002、UI-003、UI-004 | 通过 |
| REQ-003 | FE-001 | UT-001、UI-001、UI-003 | 通过 |
| REQ-004 | FE-002、INT-001 | UI-002、UI-003、UI-004 | 通过 |

## 7. 异常、清理与未覆盖项

- 过程异常：首次稳定签名因私钥缺少 `apple-tool` 分区授权返回 `errSecInternalComponent`；用户只在本机可见终端输入密码后修复，聊天、日志、报告和截图均未记录密码。修复后的最终构建、签名与安装全部通过。
- 可恢复备份：旧 `0.1.11 (12)` 安装包保存在 `/Users/panghu/.Trash/VoiceInput-0.1.11-12-pre-0.1.13-20260812.app`；键盘快捷键加入前的 `0.1.13 (14)` App 与 ZIP 也已移入废纸篓。
- 清理：临时模型地址未写入磁盘；诊断日志、登录项、TCC 权限和 API Key 均未修改。
- 未覆盖：云端连接、实时录音、权限授予 / 撤销、登录项切换和一级历史内容操作不在本次变更范围。
- 剩余阻塞：无。
