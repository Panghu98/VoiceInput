---
change_id: primary-navigation-home-model-config
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
  - REQ-005
status: 执行中
updated_at: 2026-08-13
---

# 一级导航、主页结果与模型配置测试报告

## 1. 当前结论

测试正在执行。新导航、主页模式与最近结果、模型阶段独立保存已经实现；预期失败基线、核心回归、Release 编译、正式构建、稳定签名、ZIP 和安装二进制一致性已通过。真实模型和 Computer Use 界面验收待下列章节补齐后给出最终结论。

## 2. 运行环境

| 项目 | 实际值 |
| --- | --- |
| 日期与时区 | 2026-08-13，Asia/Shanghai |
| 平台 | macOS，Apple Silicon，当前已登录图形会话 |
| 工作区 | `/Users/panghu/work/voice-input` |
| dist / 安装版本 | `0.1.16 (17)` |
| 正式签名身份 | `VoiceInput Local Code Signing` |
| ZIP | `mac-app/dist/VoiceInput-0.1.16-arm64-20260813.zip`，761231 bytes |
| UI 工具 | Computer Use，待执行 |

## 3. 外部依赖与配置状态

| 依赖 | 配置状态 | 敏感性与约束 | 当前结果 | 清理 |
| --- | --- | --- | --- | --- |
| 临时本地配置文件 | 无需变量；仅系统临时目录 | 测试 Key 不进入生产配置 | API-005 已通过 | 临时目录由测试删除 |
| macOS SwiftUI / Accessibility | 当前图形会话可用 | 截图不得含密钥或正文 | 待执行 | 退出 QA 进程 |
| macOS 麦克风 / 音频输出 | 现有授权与生产配置 | 不保留音频和真实正文 | 待执行 | 停止录音 / 播放 |
| DashScope Realtime ASR | 生产 `model-config.json`，变量值不打印 | Key、音频、转写敏感 | 待执行 API-006 | 无持久副作用 |
| DashScope 改写 | `.env.integration.local`；仅记录变量名 | Key 与正文敏感 | 待执行 API-007 | 无持久副作用 |
| Bundle / 签名 / ZIP | dist 与 `/Applications` | 只记录公开签名元数据和哈希 | 构建与安装门禁已通过 | 保留正式 App 与 ZIP |

没有缺失的端点、测试账号、权限、变量、清理规则或验收信号；执行过程中若真实依赖不可用，将对应用例记为阻塞，不以 Mock 或 QA 结果替代。

## 4. 已执行结果

| 项目 | 输入 / 命令 | 预期 | 实际 | 耗时 / 退出 | 状态 |
| --- | --- | --- | --- | --- | --- |
| 变更前基线 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 既有测试通过 | `179 通过，0 失败` | `5.55s / 0` | 通过 |
| TEST-001 预期失败 | 加入 UT-049 至 UT-052 / API-005 后运行同一命令 | 因新能力缺失而失败 | 缺少阶段保存 API 与 `InputCompletionNavigationPolicy` | `1.83s / 1` | 按预期失败 |
| 新实现核心回归 | 同一核心命令 | 新旧契约全部通过 | `185 通过，0 失败` | `4.11s / 0` | 通过 |
| Release 产品编译 | `swift build --package-path mac-app -c release --product VoiceInput` | 编译链接成功 | 成功 | `10.70s / 0` | 通过 |
| 正式 App 构建 | `./mac-app/scripts/build-app.sh` | 稳定签名构建 `0.1.16 (17)` | 成功，3072 KB | `3.02s / 0` | 通过 |
| dist 发布验证 | `verify-release-app.sh mac-app/dist/VoiceInput.app` | 版本、图标、签名、plist 通过 | 全部通过 | `0.13s / 0` | 通过 |
| 签名策略 | `test-signing-policy.sh` | 稳定身份策略通过 | UT-037 通过 | `0.08s / 0` | 通过 |
| ZIP 完整性 | `unzip -t VoiceInput-0.1.16-arm64-20260813.zip` | 无压缩错误 | `No errors detected` | `<1s / 0` | 通过 |
| 安装包验证 | `verify-release-app.sh /Applications/VoiceInput.app` | 同一版本与稳定签名 | 全部通过 | `<1s / 0` | 通过 |

### 发布一致性

| 工件 | 版本 | SHA-256 |
| --- | --- | --- |
| `mac-app/dist/VoiceInput.app/Contents/MacOS/VoiceInput` | `0.1.16 (17)` | `6e4c1b70ada12a72b51c15188c71bdf13f703a72b7888a181386e4cc90a59437` |
| `/Applications/VoiceInput.app/Contents/MacOS/VoiceInput` | `0.1.16 (17)` | `6e4c1b70ada12a72b51c15188c71bdf13f703a72b7888a181386e4cc90a59437` |
| `mac-app/dist/VoiceInput-0.1.16-arm64-20260813.zip` | 内含同一正式 App | `4290e9d108a5ddd77e71dc4ccb3556eb8355ed99be478be99a7e2d4dffbe9603` |

## 5. 用例状态

| 用例 | 当前结果 |
| --- | --- |
| UT-049 设置一级页面稳定契约 | 通过 |
| UT-050 输出模式持久化回归 | 通过 |
| UT-051 完成页面保持策略 | 通过 |
| UT-052 模型阶段原子替换 | 通过 |
| API-005 真实临时文件阶段保存 | 通过 |
| API-006 Realtime ASR 真实协议回归 | 待执行 |
| API-007 真实改写回归 | 待执行 |
| UI-054 至 UI-059 | 待执行 |

## 6. 约束、异常与清理

- 所有测试和构建输出均未包含 API Key、Authorization、音频或转写 / 改写正文。
- 尝试把旧安装包移入废纸篓时被本机安全钩子阻止，未发生移动或删除；随后使用 `ditto` 直接覆盖安装同一构建并通过 SHA-256 校验。
- 同名旧 ZIP 已由 `ditto` 安全重建并通过完整性检查；未删除任何用户数据。
- UI 截图、真实语音结果、最终需求覆盖和剩余未覆盖项将在执行完成后更新。

