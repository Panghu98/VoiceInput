---
change_id: voice-input-mvp
status: 0.1.17 (18) Web/Electron 写入修复已验收并安装
tested_at: 2026-08-14
artifact: /Users/panghu/work/voice-input/mac-app/dist/VoiceInput.app
---

# 声流原生 macOS App 测试报告

## 2026-08-14 改写完成后 Web/Electron 输入框写入修复

### 当前结论

本轮已完成。根因有两层：原实现把 AX 设置请求成功误认为 Web/Electron 已写入；第一版 HID 粘贴修复又在目标应用尚未真正成为前台时发送了全局 `Command+V`，导致三次固定 QA 文本误落到 Codex 输入区。最终实现改为剪贴板粘贴优先，通过 `NSWorkspace` 请求激活目标，并把“实际前台 PID 等于捕获目标 PID”设为全局按键硬门禁；激活未确认时只保留剪贴板并提示手动粘贴。

正式安装包在 Chrome 专用本地 Web 页中把固定文本精确写入一次，原生 `input` 事件计数为 `1`，日志为 `insertion_outcome=pasted`。核心回归 `189 通过，0 失败`；真实 `qwen-flash` 三类排版均 HTTP `200`。稳定签名 `0.1.17 (18)` 已生成版本化 ZIP、安装到 `/Applications` 并完成版本与二进制一致性验收。

```mermaid
sequenceDiagram
    participant C as Chrome 专用 textarea
    participant V as VoiceInput 0.1.17
    participant W as NSWorkspace
    participant G as 前台 PID 门禁
    participant E as CGEvent
    V->>V: 改写完成并写入剪贴板
    V->>W: 请求激活捕获的 Chrome
    W-->>G: frontmost PID = Chrome PID
    alt PID 精确一致
        V->>E: 发送一次 Command+V
        E-->>C: paste 与 input 事件
        C-->>V: 固定文本一次，input=1
    else 不一致、缺失或超时
        G-->>V: 禁止发送任何全局按键
        V-->>V: copied_to_clipboard，提示手动粘贴
    end
```

### 外部依赖与配置状态

| 外部边界 | 环境与用途 | 配置、权限与敏感性 | 清理与最终状态 |
| --- | --- | --- | --- |
| macOS Accessibility、NSWorkspace、CGEvent | 当前登录图形会话；真实 `/Applications/VoiceInput.app`；验证跨应用写入与前台 PID | 正式稳定签名已获辅助功能权限；不读取 TCC 数据库或用户正文 | 未修改权限；QA 进程与隔离偏好已清理，恢复正常正式实例 |
| Chrome 本地 Web 页 | `http://127.0.0.1:5173/qa/input-insertion-regression.html`；固定非敏感文本 | 空白 `textarea`，不使用账号、外网或持久化 | 页面不提交数据；证据只含固定 QA 文本 |
| 阿里云百炼 `qwen-flash` | 北京地域 HTTPS；三类内容感知排版回归 | Key 只从 `0600` 用户配置读取；`.env.integration.local` 已修正为 `0600`；输出不含密钥或正文 | 三次短文本推理，无远端写入或清理对象 |
| Release、签名、ZIP 与安装 | `mac-app/dist`、版本化 ZIP、`/Applications` | 只记录公开版本、签名 Authority 与 SHA-256 | 同一构建保留在 dist、ZIP 与 Applications |

### 失败基线、修复迭代与最终结果

| 用例/门禁 | 输入与预期 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| UI-060 旧实现基线 | Web 空文本框应接收固定文本一次 | 文本框为空、`input=0`，日志却为 `insertion_outcome=typed` 或 `inserted` | 真实图形会话 | 按预期失败；确认假成功 |
| UI-060 初版全局 HID | 激活捕获目标后粘贴 | 激活尚未完成时事件落入仍为前台的 Codex；用户截图确认三次固定 QA 文本误投 | 真实图形会话 | 失败；立即停止自动写入并增加硬门禁 |
| UI-060 门禁失败关闭 | Chrome 未成为系统前台时绝不发送 | Web 保持空、`input=0`；日志 `copied_to_clipboard`；Codex 未再收到文本 | 约 `1.3s` | 通过 |
| UT-053 与完整核心回归 | 粘贴优先、PID 一致才允许发送、不同或缺失均禁止 | `189 通过，0 失败` | 首次编译 `9.7s`；最终新鲜复跑 `1.00s`，退出 `0` | 通过 |
| API-008 真实改写 | `qwen-flash --formatting-cases`；三类均 HTTP 200 且语义约束通过 | ordered `997ms`、unordered `908ms`、single `777ms`；内部总耗时 `2690ms` | 命令 `7.94s`，退出 `0` | 通过 |
| UI-060 最终 Web 写入 | 空 Chrome `textarea` + 固定文本；期望一次粘贴 | 页面文本精确为“改写完成自动写入验收”，`input=1`；系统前台为 `com.google.Chrome`；日志 `insertion_outcome=pasted` | 约 `2s` | 通过 |
| Release 构建与发布门禁 | 构建、稳定签名、dist 与安装包验证 | Bundle `3084 KB`；两份 App 的版本、图标、plist、签名和非 CDHash 指定要求全部通过 | 最终构建 `10.20s`；门禁均退出 `0` | 通过 |
| ZIP 与安装一致性 | ZIP 完整、同构建安装、主二进制一致 | ZIP `763500` bytes、SHA-256 `442c3731bc5ec9b1ac62850ed7ad04d22764f01b453cb43dffcf25e3c38b2376`；dist/安装 SHA 均为 `9e1a76c0142769f2ad01d69cf97688655c31c71bdfd0f99294da6fe241adbf79` | `<1s`，退出 `0` | 通过 |
| UI-061 正式版本页 | 打开真实安装包“系统”页 | AX 树和截图均显示 `0.1.17 (18)`，辅助功能状态为可写入其他应用 | 约 `2s` | 通过 |

![UI-060 - Chrome Web 输入框精确写入一次且 input 事件为 1](../../../mac-app/qa/native-web-input-insertion-0.1.17-20260814.png)

![UI-061 - 正式安装包系统页显示 0.1.17 (18)](../../../mac-app/qa/native-settings-version-0.1.17-20260814.png)

两张证据已验证为真实 PNG。UI-060 为 `1272 × 768`、`202571` bytes、SHA-256 `05e7e6c184df9379ec6ea1b003e4d506be4fa533017fdbe38ef86776071e8a1b`；UI-061 为 `982 × 752`、`137617` bytes、SHA-256 `0b965b6edf844d6fbd218e68c3f3cc8ed31665a78dd5b2c588a990d30e15ebff`。截图不含密钥、音频或用户正文。

### 约束、异常与清理结果

- 用户截图中的三段测试文本来自失败的初版验收，不是改写结果重复生成；失败后未再操作或清理用户的 Codex 输入区，避免越权改动用户草稿。
- Apple 的 macOS 14 AppKit 激活契约表明后台激活请求不保证成功，废弃的 `activateIgnoringOtherApps` 也不能作为可靠修复；最终使用 `NSWorkspace.OpenConfiguration.activates=true`，且不论激活 API 返回什么，发送前都以实际前台 PID 作最终门禁。
- UI-060 只读取专用空白 QA 页中的固定文本和事件计数；不读取页面其他正文，不提交表单。QA 偏好域已删除，当前仅运行无 QA 参数的 `/Applications/VoiceInput.app`。
- 本地 Vite 服务与 Chrome/Codex 验收标签均已关闭；固定 QA 文本仍留在系统剪贴板，未读取或尝试恢复此前用户剪贴板内容。

## 2026-08-11 默认改写模型切换为千问 Flash

### 当前结论

本轮已完成。新安装默认与当前本机改写模型均已由 `qwen-plus` 切换为 `qwen-flash`，Plus 仍保留为设置页可选回退；实时 ASR、端点、API Key、保守改写、原声回退和顶层 `enable_thinking=false` 均未改变。两次真实 Flash 调用均为 HTTP `200`，云端分别耗时 `558ms`、`976ms`；同输入 Plus 基线为 `1926ms`，本轮观测到约 `1.97×` 至 `3.45×` 的云端加速。最终稳定签名 `0.1.9 (10)` 已生成 ZIP、覆盖安装并完成真实 UI 验收。

### 外部依赖与配置状态

| 外部边界 | 当前状态 | 敏感性与副作用 | 验收信号 |
| --- | --- | --- | --- |
| 阿里云百炼 `qwen-flash` | 北京地域 HTTPS 端点与有效 API Key；当前模型已为 `qwen-flash` | 不输出密钥或正文；两次短文本推理产生极少费用，无远端写入或清理对象 | 两次 HTTP `200`、模型精确、四字段、空 reasoning、保护词全保留 |
| 本地模型配置 | `~/Library/Application Support/VoiceInput/model-config.json`，权限 `0600` | 只改 `rewrite.model`；保留 ASR、端点、密钥和文件权限 | 脱敏读取显示 `qwen-flash`，API-003 模型门禁通过 |
| Release、签名与 UI | 正式包 `0.1.9 (10)` 已安装并运行 | 使用现有稳定签名，不修改钥匙串或 TCC | ZIP、安装 SHA、设置页“千问 Flash”与版本全部一致 |

### 实现前基线

| 门禁 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- |
| 核心回归 | `131 通过，0 失败` | `3.91s`，退出 `0` | 通过 |
| qwen-plus 同输入真实基线 | HTTP `200`；云端 `1926ms`；空 reasoning；保护词 `5/5` | `2.54s`，退出 `0` | 通过 |
| UT-039 实现前预期失败 | `131 通过，2 失败`；只有两个默认配置仍为 Plus 的断言失败 | `7.09s`，退出 `1` | 按预期失败 |
| API-003 切换前模型门禁 | `expected=qwen-flash actual=qwen-plus`；在网络调用前终止 | `2.73s`，退出 `1` | 按预期失败；无远端请求 |

### 最终回归、性能与发布结果

| 门禁 | 输入与预期 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| UT-039 与完整核心回归 | 两个默认入口为 Flash，Plus 兼容、非思考请求和既有功能不回归 | `133 通过，0 失败` | 首次通过 `8.23s`；最终新鲜复跑 `0.67s`，退出 `0` | 通过 |
| API-003 第一次真实 Flash | 当前配置必须精确为 `qwen-flash`；生产请求、四字段、空 reasoning、保护词 `5/5` | HTTP `200`；云端 `558ms`；`reasoning_tokens` 未返回；全部约束通过 | 命令 `2.95s`，退出 `0` | 通过 |
| API-003 最终真实复跑 | 同一模型、端点、测试正文与约束 | HTTP `200`；云端 `976ms`；`reasoning_tokens` 未返回；全部约束通过 | 命令 `1.62s`，退出 `0` | 通过 |
| 同输入性能观察 | Plus 基线 `1926ms`；比较 Flash 云端请求耗时 | Flash `558ms`、`976ms`，分别下降约 `71%`、`49%`，约快 `3.45×`、`1.97×` | 同日同机同端点 | 通过；非稳定 SLA |
| Release 产品构建 | `swift build --package-path mac-app -c release --product VoiceInput` | `Build complete!` | `8.42s`，退出 `0` | 通过 |
| 稳定签名 App 打包 | `./mac-app/scripts/build-app.sh` | `VoiceInput Local Code Signing`；App 约 `2628 KB` | `1.44s`，退出 `0` | 通过 |
| 发布门禁 | 对 `dist` 与 `/Applications/VoiceInput.app` 执行 `verify-release-app.sh` | `0.1.9 (10)`、图标、稳定签名、非 CDHash 指定要求与 plist 均通过 | `dist` 为 `1.93s`；安装包 `<1s`，退出 `0` | 通过 |
| ZIP 完整性与摘要 | `unzip -t`、`stat`、`shasum -a 256` | `VoiceInput-0.1.9-arm64-20260811.zip` 无错误；`668774` bytes；SHA-256 `379ecfec4e56117fb8cc502371753362601a7e6c09e0ddf8be10bfd21eac6548` | `<1s`，退出 `0` | 通过 |
| 覆盖安装与一致性 | 安装同一 `dist` 构建并比较主二进制 | 两者 SHA-256 均为 `b4321166c3c4ecad4d04ba428f4f28c28422baff52ff3dc1273fcf928390c384` | `<1s`，退出 `0` | 通过 |
| UI-053 正式安装包 | Computer Use 打开设置；读取模型 Picker 和系统版本 | 同一正式实例 AX 树读取“千问 Flash”“qwen-flash”“应用版本 0.1.9，构建 10”；API Key 仅掩码显示 | 约 `4s` | 通过 |

![UI-053 - 正式安装包改写模型为千问 Flash](../../../mac-app/qa/native-qwen-flash-model-20260811.png)

![UI-053 - 正式安装包版本为 0.1.9 (10)](../../../mac-app/qa/native-qwen-flash-version-20260811.png)

两张证据均已重新编码并验证为真实 PNG（`1100 × 760`）。模型截图 `206878` bytes、SHA-256 `4d3ee1add8cb79494e7636a4249144eebe1719552ab03cc56aacc4ed9df5fad1`；版本截图 `140422` bytes、SHA-256 `f74375be13d4a76315be5785e5e55dc2c68f0add877f2fbaeecfa50a5f1a42b0`。API Key 仅显示系统安全文本掩码，不含密钥、音频、转写或改写正文。

### 约束、异常与清理结果

- 模型配置只改变 `rewrite.model`；脱敏结构对比确认 ASR 模型、两个 Base URL、两个 API Key 配置状态和 `version` 未变，文件权限仍为 `0600`。
- 第一次预期失败核心命令在记录测试退出状态时误用了 zsh 只读变量 `status`，因此包装 shell 额外报告 `read-only variable`；测试本体已明确输出 `131 通过，2 失败`，随后改用 `test_exit`，API-003 预期失败和所有正式命令均取得准确退出状态。该异常未改动配置或访问云端。
- 两次 Flash 成功调用只有短文本推理费用，无远端持久化副作用或清理对象；`.env.integration.local` 保留供本机复验并继续由 `.gitignore` 排除。
- `qwen-plus` 枚举、Picker 和配置解码兼容仍保留。如 Flash 后续质量不满足，可在设置页切回千问 Plus；改写服务失败时生产链路继续回退本次原声。

## 2026-08-11 千问改写显式关闭思考模式

### 当前结论

本轮已完成。ASR、改写模型列表、DashScope 端点、串行 ASR → 改写边界与原声回退均保持不变；正式改写和设置页“验证改写连接”的请求体都显式发送顶层布尔值 `enable_thinking=false`。真实 `qwen-plus` 调用返回 HTTP `200`，生产解析通过，`reasoning_content` 为空且未返回 `reasoning_tokens`，保护词 `5/5` 保留。最终正式包为稳定签名 `0.1.8 (9)`，已生成 ZIP、覆盖安装并用真实设置页验收。

### 外部依赖与配置状态

| 外部边界 | 当前状态 | 变量与敏感性 | 副作用与清理 |
| --- | --- | --- | --- |
| 阿里云百炼改写 API | 本机配置存在；模型 `qwen-plus`；北京地域 HTTPS 端点；API Key 已配置；配置文件权限 `0600` | `rewrite.apiKey` 敏感且不输出；测试正文和保护词将只写入忽略的 `.env.integration.local` | 单次短文本推理，只产生少量 token 费用；无远端写副作用或清理对象 |
| 稳定代码签名 | 登录钥匙串存在一个有效 `VoiceInput Local Code Signing` 身份 | 不读取或导出私钥/口令 | 仅用于签署本轮 Release；不修改钥匙串和 TCC |
| Bundle / ZIP / 安装路径 | `0.1.8 (9)`；`mac-app/dist`、版本化 ZIP 与 `/Applications` 已一致 | 无秘密 | 保留正式 App、ZIP 与脱敏 UI 截图 |

### 实现前基线

| 门禁 | 输入与预期 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| 核心回归基线 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | `127 通过，0 失败` | `3.2s`，退出 `0` | 通过 |
| UT-038 实现前预期失败 | 增加正式改写与连接验证的 `enable_thinking=false` 断言 | `129 通过，2 失败`；只有两项关闭思考断言失败 | `5.9s`，退出 `1` | 按预期失败 |
| API-002 首次入口检查 | 执行可重复集成命令；预期读取 `--config` 与 `--env` | SwiftPM 分隔符 `--` 被误计为参数，入口在网络调用前输出用法并退出 | `2.2s`，退出 `2` | 失败；已定位为测试入口参数解析 |
| UT-038 与完整核心回归 | 修复两个请求体后重跑全部核心测试 | `131 通过，0 失败`；关闭思考、温度、JSON 与既有回归全部通过 | `5.2s`，退出 `0` | 通过 |
| API-002 真实千问改写 | 生产请求构造器 + 本机 `qwen-plus` 配置 + 忽略的本地测试正文；期望 HTTP 2xx、四字段 JSON、无 reasoning、保护词全保留 | HTTP `200`；生产解析通过；`reasoning_content` 为空；`reasoning_tokens` 未返回；保护词 `5/5` 保留 | 云端请求 `2332ms`，命令总计 `5.2s`，退出 `0` | 通过 |

### 最终回归、打包与安装结果

| 门禁 | 命令/输入 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| UT-038 与最终核心回归 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | `131 通过，0 失败` | `0.7s`，退出 `0` | 通过 |
| API-002 最终真实复跑 | `swift run --package-path mac-app -c release VoiceInputRewriteIntegrationTests -- --config ... --env ...` | HTTP `200`；请求明确 `enable_thinking=false`；四字段、生产解析、空 reasoning、保护词 `5/5` 均通过；没有输出密钥或正文 | 云端请求 `2149ms`，命令总计 `2.9s`，退出 `0` | 通过 |
| Release 产品构建 | `swift build --package-path mac-app -c release --product VoiceInput` | `Build complete!` | `1.3s`，退出 `0` | 通过 |
| 稳定签名 App 打包 | `./mac-app/scripts/build-app.sh` | `Signing mode: local`；身份 `VoiceInput Local Code Signing`；生成 `mac-app/dist/VoiceInput.app`，约 `2628 KB` | `3.3s`，退出 `0` | 通过 |
| 发布门禁 | 对 `dist` 与 `/Applications/VoiceInput.app` 分别执行 `verify-release-app.sh` | 两份 App 的 `0.1.8 (9)`、单实例、图标、稳定签名、非 CDHash 指定要求与 plist 全部通过 | 最终合并复核 `0.7s`，退出 `0` | 通过 |
| ZIP 完整性与摘要 | `unzip -t`、`stat`、`shasum -a 256` | `VoiceInput-0.1.8-arm64-20260811.zip` 无压缩错误；`668824` bytes；SHA-256 `27c537b05ec0d1cbf9ca28d4a0bedc544f845b446ec0ab904a3536521b6ffd42` | `<1s`，退出 `0` | 通过 |
| 覆盖安装与二进制一致性 | 退出旧进程后用 `ditto` 安装同一构建，再比较主二进制 | `dist` 与 `/Applications` 主二进制 SHA-256 均为 `51f020600d202e7c5dc0d1503c751b2816c4c41d6485a6cf4d4900339638971c` | `<1s`，退出 `0` | 通过 |
| UI-052 正式安装包版本 | Computer Use 打开 `/Applications/VoiceInput.app`，进入设置并滚动到系统区 | AX 树读取“改写模型，千问 Plus”和“应用版本 0.1.8，构建 9”；截图可见 `0.1.8 (9)` | 约 `4s` | 通过 |

![UI-052 - 千问非思考正式安装包显示 0.1.8 (9)](../../../mac-app/qa/native-qwen-non-thinking-version-20260811.png)

截图已重新编码为真实 PNG（`1100 × 760`，`140258` bytes），版本和系统状态可见；模型配置区域中的 API Key 仅显示系统安全文本掩码，截图不含明文密钥、音频、转写或改写正文。截图 SHA-256 为 `ef005916df5978eb01c173290e5a447217caa16df17ad5e74dce4b3cf73b2c07`。

### 约束检查、异常与清理结果

- 正式请求仍使用 `temperature=0` 与 `response_format=json_object`；输出四字段类型、保护词、原声回退及错误处理契约未放宽。
- API-002 第一次运行因 SwiftPM 参数分隔符 `--` 被入口误计为业务参数而在联网前退出 `2`；修复为过滤分隔符后，真实调用和最终复跑均通过。该异常没有产生远端请求或改动正式配置。
- `.env.integration.local` 仅保存本机非敏感固定测试正文和保护词，并由 `.gitignore` 排除；API Key 继续只从权限 `0600` 的用户配置读取。报告、命令输出和截图均未记录密钥或正文。
- 云端调用无写入副作用和远端清理对象，只产生两次成功的短文本推理费用；本地测试配置保留用于复跑。旧 `0.1.7 (8)` 已由同一 `0.1.8 (9)` 构建覆盖，当前进程来自 `/Applications/VoiceInput.app`。

## 2026-08-11 本地稳定代码签名接入

### 当前结论

稳定签名接入、版本升级、Release 打包、ZIP 和安装一致性均已完成。`0.1.7 (8)` 的 `dist` 与 `/Applications` App 都由 `VoiceInput Local Code Signing` 签名，指定要求为 `identifier "com.panghu.voiceinput" and certificate root = H"fe7688..."`，不再绑定单次构建 `CDHash`；主二进制 SHA-256 完全一致。核心回归为 `127 通过，0 失败`，真实设置页显示 `0.1.7 (8)`。

真实 TCC 状态仍显示“需要辅助功能权限”。这是旧 `0.1.6 (7)` ad-hoc/CDHash 授权迁移到新稳定身份后的首次授权门禁；构建流程不会也不应修改系统隐私数据库。用户需要在系统设置中对当前 `/Applications/VoiceInput.app` 完成一次授权，随后才能以再一次稳定签名版本构建验证授权继承。

```mermaid
sequenceDiagram
    participant OLD as 旧 0.1.6 ad-hoc
    participant KC as 登录钥匙串
    participant BUILD as Release 构建
    participant APP as 0.1.7 安装包
    participant TCC as macOS 辅助功能
    participant USER as 用户
    OLD-->>TCC: 指定要求绑定旧 CDHash
    BUILD->>KC: 解析稳定本地身份
    KC-->>BUILD: VoiceInput Local Code Signing
    BUILD->>APP: 签名、验证、ZIP、安装
    APP->>TCC: 查询当前授权
    alt 首次身份迁移未授权
        TCC-->>APP: 需要辅助功能权限
        APP-->>USER: 显示授权入口
        USER->>TCC: 手动允许当前稳定身份一次
    else 后续版本保持同一指定要求
        TCC-->>APP: 复用既有授权
    end
```

### 外部依赖与配置状态

| 外部边界 | 当前状态 | 变量与敏感性 | 清理与验收影响 |
| --- | --- | --- | --- |
| 登录钥匙串代码签名身份 | `1 valid identities found`；名称 `VoiceInput Local Code Signing`，指纹 `FE7688B684C2E685DAA36055866EDA1B40526879` | 默认不需变量；不读取、导出或记录私钥/口令 | 只读身份并用于签名；不修改证书或信任状态 |
| Release 与安装包签名 | `Authority=VoiceInput Local Code Signing`；指定要求为 Bundle ID + 证书根指纹；严格验证通过 | 无秘密；本地自签名不等同 Developer ID 或公证 | `dist`、ZIP 解包件和安装包均完成真实签名验证 |
| Accessibility / TCC | 真实设置页显示“需要辅助功能权限” | 无变量；不读取 TCC 数据库 | 未自动授权或重置；首次稳定身份迁移授权阻塞，待用户完成一次 |
| ZIP / LaunchServices / WindowServer | `VoiceInput-0.1.7-arm64-20260811.zip` 可完整解压；安装包正常启动 | 无账号、密钥、音频或正文 | 三个 `/tmp` 测试夹具因安全钩子禁止递归删除而保留，系统临时目录后续自动清理 |

### 测试先行记录

| 门禁 | 输入与预期 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| UI-049 修复前签名基线 | `codesign -dv --verbose=4` 与 `codesign -dr - /Applications/VoiceInput.app`；期望旧包暴露 ad-hoc/CDHash 问题 | `Signature=adhoc`、无 Authority、指定要求 `cdhash H\"d231...\"` | `<1s`，退出 `0` | 按预期失败 |
| UT-037 策略实现前测试 | `./mac-app/scripts/test-signing-policy.sh`；期望新策略接口尚不存在 | `source: no such file or directory: mac-app/scripts/signing-policy.sh` | `1.55s`，退出 `127` | 按预期失败 |

### 修复后自动化、打包与安装结果

| 门禁 | 命令/输入 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| UT-037 签名策略 | `./mac-app/scripts/test-signing-policy.sh` | ad-hoc、本地、Developer ID 时间戳策略、真实钥匙串默认身份和错误身份失败保护全部通过 | `0.08s`，退出 `0` | 通过 |
| 错误身份不覆盖产物 | 显式指定 `VoiceInput Missing Signing Identity` 执行构建 | 退出 `1`；失败前后现有主二进制 SHA 均为 `bc387c9c...`，没有降级或覆盖 | `1.72s` | 通过 |
| 核心回归 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | `127 通过，0 失败` | `4.70s`，退出 `0` | 通过 |
| Release 构建 | `swift build --package-path mac-app -c release` | `Build complete!` | `7.66s`，退出 `0` | 通过 |
| 稳定签名 App 打包 | `./mac-app/scripts/build-app.sh` | 输出 `Signing mode: local`、`Signing identity: VoiceInput Local Code Signing`；App `2628 KB` | `3.29s`，退出 `0` | 通过 |
| UI-049 发布签名门禁 | `verify-release-app.sh`、`codesign -dv/-dr` | Authority 为本地稳定身份；指定要求为 Bundle ID + 证书根指纹且不含 `cdhash` | `0.55s`，退出 `0` | 通过 |
| 跨构建指定要求稳定性 | 在 `/tmp` 副本中把构建号改为 `999`，再用同一身份签名 | CDHash 从 `9a8eea...` 变为 `052732...`，两份指定要求仍完全相同 | `<1s`，退出 `0` | 通过 |
| ad-hoc 发布拒绝 | 在 `/tmp` 复制本轮 App、重新 ad-hoc 签名后执行发布门禁 | 明确输出“正式发布包仍使用 ad-hoc 签名” | `<1s`，退出 `1` | 按预期拒绝 |
| ZIP 完整性与内容一致性 | `unzip -t`、解包后复跑发布门禁、比较主二进制 | 无压缩错误；`dist` 与解包件 SHA 均为 `17ec4e27...` | `0.18s`，退出 `0` | 通过 |
| ZIP 摘要 | `shasum -a 256`、`stat` | SHA-256 `2d63345dfcd5299c25aa95897e8299f6c5d1534695ea8e3b06d4e08e84778338`；`668700` bytes | `<1s`，退出 `0` | 通过 |
| 覆盖安装与一致性 | 用 `ditto` 安装同一 `dist` 构建；复跑发布门禁并比较 SHA | `dist` 与 `/Applications` 主二进制 SHA 均为 `17ec4e27...` | `0.43s`，退出 `0` | 通过 |
| UI-050 真实设置页 | Computer Use 启动 `/Applications/VoiceInput.app`、打开设置并滚动到系统区 | AX 树读取“应用版本 0.1.7，构建 8”；截图显示 `0.1.7 (8)`、麦克风可用、辅助功能待授权 | 约 `5s` | 版本通过；TCC 迁移阻塞 |

`dist` 与安装包签名信息一致：`Identifier=com.panghu.voiceinput`、`Authority=VoiceInput Local Code Signing`、`CDHash=9a8eea320454f96310bd9b8ba5a4c642ef46ebe2`、`TeamIdentifier=not set`。本地自签名没有 Apple Team ID 是预期行为；稳定性来自同一证书根指纹与 Bundle 标识组成的指定要求。

![UI-050 - 稳定签名安装包显示 0.1.7 (8) 与真实权限状态](../../../mac-app/qa/native-stable-signing-version-20260811.png)

截图已转换为真实 PNG（`1100 × 760`），版本、麦克风和辅助功能状态可见；API Key 只显示系统安全文本掩码，不含明文密钥、音频、转写或改写正文。

### 清理结果、未覆盖项与下一步

- 没有修改、导出或删除钥匙串身份，也没有读取或改写 TCC 数据库。旧 `0.1.6` 已由 `0.1.7 (8)` 正式包覆盖，当前运行进程来自 `/Applications/VoiceInput.app`。
- ZIP 解包证据目录 `/tmp/voiceinput-zip-check.tHhyRT`、指定要求夹具 `/tmp/VoiceInput-stable-dr-v2-20260811.app` 与 ad-hoc 拒绝夹具 `/tmp/VoiceInput-adhoc-release-gate-20260811.app` 暂时保留；自动清理命令被本机安全钩子阻止，三者只含本轮公开 App 产物，不含密钥或用户数据。
- 指定要求第一次比较命令把 `codesign` 的 `Executable=` 路径一并纳入字符串，导致测试脚本退出 `1`；随后只提取最后一行 designated requirement 重新比较并通过。该异常只影响测试输出解析，没有改动正式 App。
- UI-049、UI-050 与 INT-013 已通过；UI-051/INT-014 的辅助功能继承正向边界仍阻塞。用户需在“系统设置 → 隐私与安全性 → 辅助功能”对 VoiceInput 关闭后重新打开（仍无效则移除旧条目后重新添加 `/Applications/VoiceInput.app`），回到 App 点击“重新检查”。完成后需再发布一个使用同一身份的版本，才能真实证明后续重打包不再重复授权。

## 2026-08-11 自动化模拟、当前输入框写入与 Fn 二次按下

### 当前结论

三项代码变更均已实现并交付为 `0.1.6 (7)`：隔离 QA 启动参数可以用固定文本自动走完“开始 → 浮层 → 完成 → 结果/写入”链路且不访问麦克风与云端；完成处理时优先重新捕获当时的当前输入框，再回退录音开始目标和剪贴板；单独 Fn 固定为第一次按下开始、释放保持、第二次按下结束。最终新鲜核心回归为 `127 通过，0 失败`，Release、App、安装包、版本化 ZIP 和设置页版本门禁均通过。

真实操作系统边界没有被 Mock 替代：正式安装包当前仍显示“需要辅助功能权限”，因此 UI-046 的 TextEdit 自动写入和 UI-047 的物理 Fn 子用例记为阻塞。模拟完成后精确文本已进入剪贴板，证明权限缺失时的降级路径可用；待用户授权当前 `/Applications/VoiceInput.app` 后仍需补跑这两个正向用例。

```mermaid
sequenceDiagram
    participant QA as 隔离模拟脚本
    participant APP as VoiceInput 0.1.6
    participant UI as 独立录音浮层
    participant AX as 当前/开始输入目标
    participant PB as 系统剪贴板
    QA->>APP: 传入固定正文、隔离配置与延迟
    APP->>APP: Fn pressed 启动；released 保持
    APP->>UI: 展示正在听与“再按 Fn 结束”
    APP->>APP: 第二次 Fn pressed 完成同一处理链路
    APP->>AX: 完成时重新捕获当前焦点输入框
    alt 当前普通输入框且辅助功能已授权
        AX-->>APP: 可写
        APP->>AX: 写入最终文本
    else 当前为安全字段
        AX-->>APP: 禁止自动写入
        APP->>PB: 保留完整文本供手动粘贴
    else 当前目标不可用或权限缺失
        APP->>AX: 尝试录音开始目标
        alt 开始目标仍不可写
            APP->>PB: 剪贴板降级并明确提示
        end
    end
    QA->>APP: 退出隔离实例并清理临时配置
    APP-->>QA: 正式安装包恢复运行
```

### 外部依赖与配置状态

| 外部边界 | 当前状态 | 敏感性与变量 | 清理与验收影响 |
| --- | --- | --- | --- |
| 麦克风、ASR、改写服务 | 模拟路径未访问 | 无变量；隔离模型配置文件，不读取正式 API Key、音频或正文配置 | 日志只记录固定文本字符数；不产生调用、费用或配额消耗 |
| macOS WindowServer / LaunchServices | 可用，已运行正式 App 与独立录音浮层 | 无变量；固定无敏感 QA 文本 | 隔离 QA 实例已退出，正式实例 PID `56852` 已恢复 |
| macOS Accessibility / TCC | 正式包显示“需要辅助功能权限”；签名为 ad-hoc，钥匙串 `0 valid identities found` | 不读取目标正文，不修改 TCC | 未自动授权；真实写入与物理 Fn 正向用例阻塞 |
| TextEdit | 使用空白测试文档，焦点位于普通文本输入区 | 固定文本“自动化模拟输入验收” | 未写入正文，测试窗口已关闭；未执行保存或删除操作 |
| 物理 Fn | Computer Use 不能发送系统级 Fn | 无变量 | 无人手动按键时物理边界保留阻塞 |
| 本地文件系统与 ZIP | 构建、安装和归档 `0.1.6 (7)` | 无账号或密钥；只处理项目产物与隔离临时文件 | QA 临时目录已清理，ZIP 完整性与二进制一致性通过 |

### 测试先行记录

| 门禁 | 输入与预期 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| 实现前核心基线 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | `115 通过，0 失败` | `0.98s`，退出 `0` | 通过 |
| 实现前 Release 基线 | `swift build --package-path mac-app -c release` | `Build complete!` | `0.59s`，退出 `0` | 通过 |
| UT-034 至 UT-036 预期失败 | 加入模拟参数、目标策略与 Fn Toggle 契约后运行核心测试 | 编译器报告三项新类型/接口不存在 | `1.32s`，退出 `1` | 按预期失败 |

### 修复后自动化、打包与安装结果

| 门禁 | 命令/输入 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| UT-034 至 UT-036 与完整核心回归 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | `127 通过，0 失败` | `0.75s`，退出 `0` | 通过 |
| Release 构建 | `swift build --package-path mac-app -c release` | `Build complete!` | `0.63s`，退出 `0` | 通过 |
| Release App 打包 | `./mac-app/scripts/build-app.sh` | 生成并 ad-hoc 签名 `VoiceInput.app`，包体 `2628 KB` | `1.45s`，退出 `0` | 通过 |
| 发布包门禁 | `./mac-app/scripts/verify-release-app.sh`；随后对安装包复跑 | `0.1.6 (7)`、单实例、图标、签名及 plist 全部通过 | `0.10s` 与 `<1s`，退出 `0` | 通过 |
| 脚本语法 | `zsh -n` 检查模拟、构建与发布验证脚本 | 无语法错误 | `<1s`，退出 `0` | 通过 |
| 覆盖安装与一致性 | `ditto` 安装；比较 `dist` 与 `/Applications` 主二进制 | 两者 SHA-256 均为 `ec49fc5849b7d9b7fe8ecca9bc78d38c31f124f7b163c98a131fc096ace2b58a` | `<1s`，退出 `0` | 通过 |
| ZIP 完整性 | `unzip -t mac-app/dist/VoiceInput-0.1.6-arm64-20260811.zip` | `No errors detected`；`669083` bytes | `<1s`，退出 `0` | 通过 |
| ZIP 摘要 | `shasum -a 256` | `ed1867a7837581d0450bcb03ba6fc010b319a74b377e6a259be2ec949696b6ec` | `<1s`，退出 `0` | 通过 |
| UI-048 安装版本 | Computer Use 重新打开刚覆盖安装的 `/Applications/VoiceInput.app` 并进入设置 | AX 树读取“应用版本 0.1.6，构建 7” | 约 `1.7s` | 通过 |

签名检查为 `Identifier=com.panghu.voiceinput`、`Signature=adhoc`、`TeamIdentifier=not set`、`CDHash=d23154285ea0a30e290f4331e92b61c9625a3cb5`。本机没有可用开发者签名身份，这会导致重打包后的 TCC 辅助功能授权不能稳定沿用。

### Computer Use 与真实边界结果

| 用例 | 需求 | 输入、操作与预期 | 实际输出与约束 | 耗时 | 结果 |
| --- | --- | --- | --- | --- | --- |
| UI-045 自动模拟完整链路 | REQ-038、REQ-040 | 以隔离偏好域、隔离模型/历史文件、固定正文和 30 秒延迟启动安装包；预期无需说话即可显示浮层并自动完成 | AX 与截图显示独立窗口“正在听 · 00:14”、固定模拟文字和“再按 Fn 结束”；日志出现 `qa_simulation started → recording.finish_requested → qa_simulation completed → input.completed`，未调用麦克风或云端 | 浮层检查约 `14s`，完整等待约 `30s` | 通过 |
| UI-046 完成后写入当前 TextEdit | REQ-039 | TextEdit 普通输入区保持焦点；模拟完成后预期写入当前框，权限不足时必须保留剪贴板 | TextEdit AX 树确认普通输入区有焦点但正文为空；正式包无辅助功能权限，当前/开始目标写入均不可用；剪贴板 SHA 与固定 QA 文本一致，日志记录 `target_choice=captured`、`insertion_outcome=clipboard` | 约 `31s` | 阻塞（降级通过） |
| UI-047 Fn 二次按下 | REQ-040 | 设置页应固定显示按键切换；物理 Fn 应第一次开始、第二次结束 | 设置页 AX 与截图显示 Fn、禁用的“按键切换”选择器和“按一次开始、再按一次结束”；UT-036 状态机通过。Computer Use 不能发送系统 Fn，且当前包无辅助功能权限 | 设置页约 `1.5s` | 设置通过；物理子用例阻塞 |
| UI-048 版本与安装包 | REQ-037 | 最终正式安装包设置页、plist、脚本和 ZIP 文件名均应为 `0.1.6 (7)` | 设置页 AX/截图、两个 plist、发布脚本和 `VoiceInput-0.1.6-arm64-20260811.zip` 一致 | 约 `1.7s` | 通过 |

![UI-045 - 隔离模拟启动独立录音浮层](../../../mac-app/qa/native-qa-simulated-input-20260811.png)

![UI-046 - TextEdit 当前输入区因辅助功能未授权保持空白](../../../mac-app/qa/native-current-input-insertion-20260811.png)

![UI-047 - Fn 固定为按一次开始再按一次结束](../../../mac-app/qa/native-fn-toggle-settings-20260811.png)

![UI-048 - 正式安装包显示 0.1.6 (7)](../../../mac-app/qa/native-version-settings-20260811.png)

四张证据均已重新编码为真实 PNG，并使用 `file` 与视觉检查确认可渲染；截图中的 API Key 仅为系统安全文本掩码，不含明文密钥、音频或用户输入正文。

### 清理结果、未覆盖项与下一步

- 隔离 QA 进程已退出，`/tmp/VoiceInputQA.SimulatedInput.7P7X59` 已删除；正式历史与模型配置未由模拟脚本读取或写入。
- 空白 TextEdit 测试窗口已关闭；测试没有执行保存、删除或覆盖用户文档。正式 `VoiceInput 0.1.6 (7)` 已恢复运行。
- 未覆盖项只有真实辅助功能正向边界：用户需在“系统设置 → 隐私与安全性 → 辅助功能”重新允许当前 `/Applications/VoiceInput.app`。授权后补跑 UI-046（当前焦点 TextEdit 自动写入）和 UI-047（物理 Fn 两次按下），才能把两个阻塞子用例改为通过。

## 2026-08-10 版本展示与每次完成后强制打包

### 当前结论

REQ-037 已完成并通过真实安装包验收。设置页“系统”分组现在从当前运行 Bundle 只读显示 `0.1.5 (6)`；源码、`dist`、`/Applications` 与发布验证脚本均为同一版本，`dist` 和安装包主二进制 SHA-256 完全一致。版本化 ZIP 已生成且完整性检查通过。

```mermaid
sequenceDiagram
    participant TEST as 核心与 Release 门禁
    participant BUILD as 打包与 ZIP
    participant APP as Applications 正式安装包
    participant UI as 设置页真实验收
    TEST->>TEST: UT-033 与完整回归 115/115
    TEST->>BUILD: 构建 0.1.5 (6)
    BUILD->>BUILD: 签名、plist、图标、ZIP 完整性校验
    BUILD->>APP: 覆盖安装同一构建
    APP->>UI: 读取当前 Bundle 版本
    UI-->>TEST: AX 与截图均显示 0.1.5 (6)
    alt 任一门禁失败
        TEST-->>BUILD: 停止交付并记录失败或阻塞
    else 全部门禁通过
        TEST-->>APP: 保留新版本为本轮正式安装结果
    end
```

### 外部依赖与配置状态

| 外部边界 | 用途 | 环境/端点 | 权限、变量与敏感性 | 测试数据与清理 |
| --- | --- | --- | --- | --- |
| macOS Bundle / LaunchServices | 从正式安装包读取版本并打开设置页 | 本机 `/Applications/VoiceInput.app`；无网络端点 | 无账号、密钥或环境变量；不新增 TCC 权限 | 固定版本 `0.1.5 (6)`；最终覆盖安装同一构建 |
| 本地文件系统与 ZIP | 生成、校验 Release App 和版本化归档 | `mac-app/dist` 与 `/Applications` | 无敏感变量；只处理项目产物 | 校验主二进制 SHA-256 和 `unzip -t`；不删除用户数据 |

本轮不访问云端模型、麦克风、API Key、音频、转写正文或用户文档；Computer Use 仅在最终正式包中读取普通设置与版本文案。

### 测试先行记录

| 门禁 | 输入与预期 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| 实现前核心基线 | `swift run --package-path mac-app -c release VoiceInputCoreTests`；期望原有用例全绿 | `111 通过，0 失败` | `3.26s`，退出 `0` | 通过 |
| 实现前 Release 基线 | `swift build --package-path mac-app -c release` | Build complete | `0.61s`，退出 `0` | 通过 |
| UT-033 预期失败 | 新增完整版本、缺构建号与字段缺失用例后运行核心测试 | 编译失败：`cannot find 'ApplicationVersion' in scope` | `1.16s`，退出 `1` | 按预期失败 |

### 修复后自动化、打包与安装结果

| 门禁 | 命令/输入 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| 核心回归 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | `115 通过，0 失败`；UT-033 四个断言通过 | `7.68s`，退出 `0` | 通过 |
| Release 构建 | `swift build --package-path mac-app -c release` | `Build complete!` | `8.62s`，退出 `0` | 通过 |
| Release App 打包 | `./mac-app/scripts/build-app.sh` | `VoiceInput.app`，`2576 KB`，ad-hoc 签名 | `1.38s`，退出 `0` | 通过 |
| 发布包门禁 | `./mac-app/scripts/verify-release-app.sh` | `0.1.5 (6)`、单实例、图标、签名及 plist 全部通过 | `1.33s`，退出 `0` | 通过 |
| 覆盖安装 | `ditto mac-app/dist/VoiceInput.app /Applications/VoiceInput.app` 后复跑发布包门禁 | 安装包版本 `0.1.5 (6)`，校验通过 | 复制 `<0.01s`，退出 `0` | 通过 |
| 安装一致性 | 比较 `dist` 与 `/Applications` 主二进制 SHA-256 | 两者均为 `40515fa222e7b5ce5861755cf41d87294711b1528b6a1fcf904f27b3a5b4dab7` | `<1s`，退出 `0` | 通过 |
| ZIP 完整性 | `ditto -c -k --sequesterRsrc --keepParent`；`unzip -t` | `VoiceInput-0.1.5-arm64-20260811.zip`，`644 KB`，无压缩错误 | 打包 `0.07s`；检查 `0.01s`；退出 `0` | 通过 |
| ZIP 摘要 | `shasum -a 256` | `dc29c74b28e763bbc36422ee37d9a3c8200e62529112156ec03262181c11a61b` | `<1s`，退出 `0` | 通过 |

源码、`dist` 与安装包的 `CFBundleShortVersionString` 均为 `0.1.5`，`CFBundleVersion` 均为 `6`。运行中正式实例 PID 为 `53359`。

### UI-044 真实设置页验收

| 检查点 | 输入与预期 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| 正式安装包启动 | Computer Use 打开 `/Applications/VoiceInput.app` 并进入“设置” | 启动正常；设置页可读取 | 约 `4s`；无 CLI 退出码 | 通过 |
| 版本可见与可访问性 | 滚动到“系统”；期望显示 `0.1.5 (6)` | 截图可见版本；AX 树返回“应用版本 0.1.5，构建 6” | 约 `1s`；无 CLI 退出码 | 通过 |
| 隐私约束 | 截图不得包含 API Key、音频、转写或用户正文 | 截图仅包含系统、诊断日志和权限状态，不含密钥或正文 | `<1s` | 通过 |

![UI-044 - 正式安装包设置页版本 0.1.5 (6)](../../../mac-app/qa/native-settings-version-20260811.png)

### 异常、清理与剩余门禁

- UT-033 的编译失败是实现前预期失败，完成实现后已由 `115/115` 回归取代；本轮没有未解决的 REQ-037 异常。
- 安装前正常结束旧 VoiceInput 进程，未删除用户偏好、模型配置、日志或历史；未点击任何麦克风/辅助功能授权按钮。最终 `0.1.5 (6)` 正式实例保持运行。
- 当前构建脚本默认使用 ad-hoc 签名（`Signature=adhoc`、无 Team Identifier）。每次重建会改变 CDHash，macOS 可能要求重新确认辅助功能授权；这不影响 UI-044，但会继续影响既有 UI-042 物理 Fn/跨应用输入验收，稳定开发者签名仍是单独的发布门禁。

## 2026-08-10 跨应用录音状态浮层修复

### 当前结论

UI-043 修复前预期失败已在真实 macOS WindowServer 与前台 TextEdit 中稳定复现。`0.1.3 (4)` 的录音面板是 `ContentView` 主窗口内部 Overlay；VoiceInput 前台时 Accessibility 树只有一个 `标准窗口 声流, ID: main`，面板表现为该窗口内部“正在听”按钮。TextEdit 空白文档成为前台并保持文本区焦点后，屏幕底部没有任何独立录音状态窗口，VoiceInput 窗口树也没有第二个面板窗口。

```mermaid
sequenceDiagram
    participant QA as UI-043 确定性声纹
    participant MAIN as 声流主窗口
    participant WS as macOS WindowServer
    participant TE as TextEdit
    QA->>MAIN: recorderState=recording
    MAIN-->>WS: 只在主窗口内部绘制 RecorderPanel
    TE->>WS: 成为前台并保持文本区焦点
    WS-->>TE: TextEdit 遮住声流主窗口
    WS-->>QA: 无独立录音状态窗口（预期失败）
```

### 外部依赖与配置状态

| 外部边界 | 环境/端点 | 权限与变量 | 测试数据 | 清理状态 |
| --- | --- | --- | --- | --- |
| macOS WindowServer / Accessibility 窗口树 | 当前 Apple Silicon macOS 26.5.2 图形会话 | 无需麦克风、辅助功能或额外变量 | `--waveform-preview`；固定无敏感提示“UI-043 修复前窗口基线” | QA 进程将在修复实现前结束并替换；未改系统设置 |
| TextEdit | 本机 `com.apple.TextEdit` 空白未保存文档 | 无额外权限或变量 | 空文本区，不读取或写入用户正文 | 测试文档保持空白，最终验收后关闭且不保存 |

未访问云端模型、麦克风、用户正式历史、API Key 或转写正文；没有弹出或接受任何 TCC 授权。

### UI-043 修复前实际结果

| 项目 | 输入与预期 | 实际输出 | 耗时/退出状态 | 结果 |
| --- | --- | --- | --- | --- |
| 启动确定性录音状态 | `/Applications/VoiceInput.app --waveform-preview --qa-live-transcript 'UI-043 修复前窗口基线' --qa-defaults-suite VoiceInputQA.RecorderOverlayBaseline20260810`；期望观察当前窗口结构 | 进程 PID `50309`；VoiceInput AX 树只有 `标准窗口 声流, ID: main`，录音状态是主窗口内部按钮 | 进程出现 `<1s`；启动成功 | 通过（基线） |
| 前台 TextEdit 可见性 | 新建空白文档并保持 `文本输入区 First Text View` 焦点；修复前期望浮层不可见 | TextEdit 为前台，截图中无录音状态浮层；VoiceInput 仍无第二窗口 | Computer Use 约 `10s`；无 CLI 退出码 | 按预期失败 |
| 隐私与约束 | 不使用密钥、音频、转写或用户文档正文 | 只使用固定 QA 状态字符串；空白文档未修改 | `<1s` | 通过 |

![UI-043 修复前 - TextEdit 前台无独立浮层](../../../mac-app/qa/native-global-recorder-overlay-before-20260810.png)

### 当前异常、未覆盖项与下一步

- 异常：首次 `open -a` 返回 LaunchServices `-600`，但进程随后已正常出现并可由 Computer Use 读取；复核时不把该提示计为 App 启动失败。
- 清理：修复前 QA 进程与空白 TextEdit 文档将在安装新包前退出；当前未保存任何文档。
- 下一步：实现独立非激活 `NSPanel`，完成核心/Release/发布包门禁后，用同一 TextEdit 边界验证浮层可见、焦点不变和主窗口不前置，并保存修复后截图。
- 未覆盖：多显示器、全屏与跨 Space 保持待修复后评估可安全自动化程度；未验证前不会标记通过。

## 2026-08-09 跨应用写入与 Fn 快捷键完善

### 结论

跨应用输入缺口已补齐并安装为 `0.1.3 (4)`。快捷键监听继续使用两条真实系统路径：普通组合键由 Carbon `RegisterEventHotKey` 全局注册，单独 Fn 由本地/全局 `NSEvent.flagsChanged` 监听；全新偏好默认值已改为 Fn，已有用户显式保存的组合不被覆盖。

录音开始前会捕获当时的外部前台应用和焦点 AX 元素，但不读取目标正文。ASR 与改写完成后优先设置 `kAXSelectedTextAttribute`；目标不支持 AX 直写但应用仍存在时，把同一最终文本放入剪贴板并向原进程发送 `Command+V`；目标失效或辅助功能不可用时保留完整剪贴板结果并明确提示。安全文本框在麦克风启动前阻止录音，取消、ASR 失败和空结果不会执行写入。

```mermaid
sequenceDiagram
    participant IM as 外部 IM 或文档
    participant HK as 全局快捷键
    participant APP as VoiceInput 0.1.3
    participant AX as macOS Accessibility
    participant PB as 系统剪贴板
    IM->>HK: 用户在文本框按下 Fn/组合键
    HK->>APP: 捕获原应用与焦点后开始录音
    APP->>APP: ASR 最终文字后串行改写
    alt AX 目标可写
        APP->>AX: 设置选中文字
        AX-->>IM: 写入原光标位置
    else AX 直写失败且应用仍存在
        APP->>PB: 保存最终文本
        APP->>IM: 定向 Command+V
    else 目标失效或权限不可用
        APP->>PB: 保留完整最终文本
        APP-->>IM: 提示手动粘贴
    end
```

### 测试先行与自动化证据

| 门禁 | 输入与期望 | 实际输出 | 耗时 | 结果 |
| --- | --- | --- | --- | --- |
| 修复前基线 | 原实现运行核心回归 | `105 通过，0 失败` | `3.51s` | 通过 |
| UT-032 预期失败 | 加入默认 Fn 与写入结果契约后运行 | 按预期编译失败：`CrossApplicationTextInsertionOutcome` 不存在 | `1.12s` | 通过 |
| 修复后核心回归 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | `111 通过，0 失败` | `2.43s` | 通过 |
| Release 打包 | `./mac-app/scripts/build-app.sh` | 生成并签名 `dist/VoiceInput.app`，包体 `2544 KB` | `9.72s` | 通过 |
| 发布包门禁 | `./mac-app/scripts/verify-release-app.sh` | `0.1.3 (4)`、单实例、图标、签名与 plist 全部通过 | `0.45s` | 通过 |
| 安装一致性 | 比较 `dist` 与 `/Applications` 主二进制 SHA-256 | 均为 `b1040e13...c30a` | `<1s` | 通过 |
| ZIP 完整性 | `unzip -t VoiceInput-0.1.3-arm64-20260809.zip` | `No errors detected` | `0.07s` | 通过 |

UT-032 覆盖全新偏好默认 Fn、旧普通组合兼容，以及 AX 直写、定向粘贴和剪贴板降级三种结果语义。核心套件其余 105 项全部继续通过。

### Computer Use 与物理门禁

| 用例 | 真实输入与检查点 | 实际结果 | 结果 |
| --- | --- | --- | --- |
| UI-041 默认 Fn 与权限反馈 | 以全新隔离 `UserDefaults` 启动安装包；查看首页和设置页 | 首页“快捷键”为 `Fn`；设置页“录音快捷键”为 `Fn`，并真实显示“单独使用 Fn 需要辅助功能权限”和“辅助功能 需要辅助功能权限”，授权入口可见 | 通过 |
| UI-042 外部 App 物理 Fn 输入 | 需要麦克风、辅助功能、物理 Fn 与外部普通文本框 | 当前安装包真实显示麦克风与辅助功能均未授权；Computer Use 的按键只定向到指定 App，不能触发系统级全局 Fn | 阻塞 |

UI-041 没有点击麦克风或辅助功能授权按钮，没有替用户接受 TCC 权限；验收后已退出隔离偏好实例并重新启动正常安装实例。正式模型配置和历史未被改写。

![UI-041 全新偏好默认 Fn](/Users/panghu/work/voice-input/mac-app/qa/native-global-fn-home-20260809.png)

![UI-041 辅助功能真实状态](/Users/panghu/work/voice-input/mac-app/qa/native-global-fn-settings-20260809.png)

### 产物与剩余手工验收

- App：`/Users/panghu/work/voice-input/mac-app/dist/VoiceInput.app`，已安装到 `/Applications/VoiceInput.app`。
- ZIP：`/Users/panghu/work/voice-input/mac-app/dist/VoiceInput-0.1.3-arm64-20260809.zip`，`630 KB`，SHA-256 `d7c6942297cab52d3da7d490342c14d6a24094344101b2fc097b121b4421f2b3`。
- 用户在 macOS“隐私与安全性”中允许声流访问麦克风和辅助功能后，仍需在外部 IM 或 TextEdit 用物理 Fn 完成 UI-042：按下开始、松开结束、最终文本进入原输入框；再验证目标关闭时剪贴板降级，以及安全文本框不启动麦克风。

## 2026-08-09 Qwen-ASR Text Frame 与会话验证修复

### 结论

“Socket未连接”的根因已修复并完成云端正向协议、Release 包和真实 App 设置页验证。应用此前把所有 JSON 客户端事件装进 WebSocket Binary Frame；Qwen-ASR 在接受升级并返回 `session.created` 后以 Close Code `1011` 关闭，URLSession 最终表现为 POSIX `57`。相同 JSON 改为 UTF-8 Text Frame 后，真实服务稳定返回 `session.updated` 与 `session.finished`。

设置页旧验证器只在 WebSocket `didOpen` 时成功，因此会把“升级成功、会话随即被协议层关闭”误报为“连接可用”。当前验证器会发送正式 `session.update` 文本事件，只在收到 `session.updated` 后成功；服务端 `error`、提前结束、超时和网络断开都会失败。

```mermaid
sequenceDiagram
    participant App as VoiceInput 0.1.2
    participant WS as Qwen-ASR WebSocket
    participant UI as 设置页 / Computer Use
    App->>WS: Upgrade + Authorization
    WS-->>App: session.created
    App->>WS: Text Frame session.update
    alt 会话接受
        WS-->>App: session.updated
        App-->>UI: 连接可用
    else 协议拒绝或断线
        WS-->>App: error / close / timeout
        App-->>UI: 可行动错误，不伪报成功
    end
```

### 根因与修复

| 项目 | 修复前证据 | 当前实现 | 验收结果 |
| --- | --- | --- | --- |
| WebSocket 帧类型 | `session.created` 后 239–751 ms 内断线；受控 Binary Frame 探针复现 POSIX 57 / Close 1011 | `session.update`、`input_audio_buffer.append`、`commit`、`session.finish` 全部使用 UTF-8 Text Frame | API-001 收到 `session.created → session.updated → session.finished` |
| 会话字段 | 客户端额外发送服务端 ASR 协议未声明的 `modalities` | 移除 `modalities`，保留 PCM、16 kHz、中文与手动 turn detection | UT-030 约束消息结构 |
| 连接验证 | `didOpen` 即显示成功，无法发现协议层拒绝 | 收到 `session.updated` 才成功；服务错误或提前结束失败 | Computer Use 点击真实“验证ASR连接”后显示“连接可用” |
| 诊断 | URLSession 错误类别粗略，缺少 WebSocket Close Code | 增加 POSIX 数字分类、Close Code 和 reason 是否存在；不记录 reason、密钥、音频或正文 | Release 编译通过；新日志只出现脱敏验证成功事件 |

### 测试先行与自动化证据

| 门禁 | 输入与期望 | 实际输出 | 耗时 | 状态 |
| --- | --- | --- | --- | --- |
| 修复前基线 | 原实现运行核心回归 | `99 通过，0 失败` | `2.79s` | 通过 |
| 预期失败 | 加入 UT-030/UT-031，要求 builder 返回 `String` 且存在会话门禁 | 按预期编译失败：现有返回值为 `Data`，`ASRSessionValidationGate` 不存在 | `1.16s` | 通过 |
| 修复后核心回归 | `swift run -c release VoiceInputCoreTests` | `105 通过，0 失败` | 增量重跑 `0.63s` | 通过 |
| Release 编译 | `swift build -c release` | `Build complete` | `8.15s` | 通过 |
| API-001 云端协议 | `swift scripts/verify-asr-realtime-protocol.swift --config <model-config.json>`；只发文本控制事件 | `session.created` 226 ms、`session.updated` 103 ms、`session.finished` 61 ms，总计 393 ms | `1.06s` | 通过 |
| Release 打包 | `./scripts/build-app.sh` | 生成并签名 `dist/VoiceInput.app`，包体 `2528 KB` | `1.34s` | 通过 |
| 发布门禁 | `./scripts/verify-release-app.sh` | `0.1.2 (3)`、单实例、图标尺寸、签名和 plist 全部通过 | `1.39s` | 通过 |

API-001 只输出模型、主机、路径、事件类型和耗时；不输出 API Key、Authorization、服务端正文、音频或转写内容。

### 安装与 Computer Use 验收

| 项目 | 期望 | 实际结果 | 状态 |
| --- | --- | --- | --- |
| 安装版本 | `/Applications/VoiceInput.app` 为本次 Release | `0.1.2 (3)` | 通过 |
| 二进制一致性 | `dist` 与安装版完全一致 | SHA-256 均为 `d02d0c6d86917f3f4001cc5a772bcbd2723d8d868a77d97a7df8c43faf4f1e8f` | 通过 |
| 设置页 ASR 验证 | 必须建立会话并收到 `session.updated` | Computer Use 点击“验证ASR连接”，约 `2.3s` 后页面显示“连接可用” | 通过 |
| 日志 | 新版验证没有 Socket 错误且不含敏感正文 | 新版启动后记录 `validation request.started → request.succeeded`，未新增 `session.terminated` | 通过 |
| 正式数据边界 | 安装和 UI 验收不改写配置与历史 | 配置 SHA-256 仍为 `2fc7c80f...c30ea`；历史仍为 `31893486...b751` | 通过 |
| 真实录音 | 麦克风授权后执行开始、说话、结束和历史验证 | App 明确显示“需要麦克风权限”；未替用户接受权限，也未把环境音频发送到云端 | 待用户授权 |

Computer Use 视觉证据：`mac-app/qa/asr-session-validation-0.1.2-20260809.jpeg`，页面的 ASR 卡片显示绿色“连接可用”，API Key 仍为安全文本掩码。

### 发布产物与剩余手工门禁

- App：`mac-app/dist/VoiceInput.app`，已安装到 `/Applications/VoiceInput.app`。
- ZIP：`mac-app/dist/VoiceInput-0.1.2-arm64-20260809.zip`，`622 KB`，SHA-256 `66cfcbf121c413122c9e1a3e4eb1583f5e45892baa098a04d6ce865b9843d413`；`unzip -t` 无错误。
- 用户完成 macOS 麦克风授权后，仍需用物理 `Option + ←` 按住说一句不同于旧夹具的短句，松开后确认浮层无“Socket未连接”、历史正文与本次语音一致。Computer Use 的定向按键接口不能触发系统级全局快捷键，因此该物理门禁没有被伪造为通过。

## 2026-08-09 单实例、真实结果与应用图标修复

### 结论

三个用户问题已完成实现、安装和真实 UI 验收。窗口重复出现的根因是 `/Applications/VoiceInput.app` 与工作区 `dist/VoiceInput.app` 为两份不同版本的 Bundle，旧系统允许它们同时运行；当前包声明禁止多实例，并移除了主窗口首次出现时无条件抢焦点的动作。固定正文的直接来源是旧安装包写入的四条历史夹具；当前 App 的完成链路仍使用本次 ASR 与改写结果，同时只在展示层隔离精确匹配的旧夹具，不删除或重写用户历史文件。

新图标采用两色扁平设计：紫色底上的“声波汇入文本插入光标”符号。构建脚本从受控 SVG 生成标准 PNG/Iconset/ICNS，发布包通过 `CFBundleIconFile` 使用该资源；安装后刷新 LaunchServices/Finder 缓存，Finder 已显示新图标。

### 根因与修复

| 问题 | 根因证据 | 修复 | 验收结果 |
| --- | --- | --- | --- |
| 窗口被重复唤起 | 修复前分别打开工作区包和旧 `/Applications` 包可同时得到 2 个进程，且两个主二进制哈希不同 | `LSMultipleInstancesProhibited=true`；主界面 `onAppear` 不再无条件激活；安装当前包替换旧副本 | 从 `/Applications` 启动后再打开 `dist`、执行 `open -n`，最终只有 1 个进程；AX 树只有 1 个 `标准窗口 声流, ID: main` |
| 结果始终是固定句子 | 正式历史文件含 4 条完全相同的旧验收记录；旧安装包仍是 2026-08-05 版本 | 新增精确旧夹具隔离策略；正式路径禁用 QA 自动完成参数；本次结果继续由 `SpeechResultFactory` 接收 ASR/改写输出 | 历史页显示空状态且不出现固定正文；正式历史文件 SHA-256、大小 `1831` bytes、修改时间 `2026-08-09 21:03:52 +0800` 均未变化 |
| 没有正式应用图标 | 旧发布报告已确认 Bundle 未包含图标资源 | 新增两色 SVG、PNG、ICNS、生成脚本和发布包验证脚本；版本更新为 `0.1.1 (2)` | 安装包图标元数据、标准尺寸、签名和 plist 全部通过；Finder 实图验收通过 |

### 自动化、构建与安装证据

| 门禁 | 命令/操作 | 实际结果 | 状态 |
| --- | --- | --- | --- |
| 测试先行 | 先加入 UT-029 后运行核心测试 | 按预期编译失败：缺少 `LegacySyntheticHistoryPolicy` | 通过 |
| Swift 核心回归 | `swift run -c release VoiceInputCoreTests` | `99 通过，0 失败` | 通过 |
| Release 打包 | `./scripts/build-app.sh` | 生成 `dist/VoiceInput.app`，包含 PNG/ICNS 并完成 ad-hoc 签名 | 通过 |
| 发布包门禁 | `./scripts/verify-release-app.sh` 分别检查 `dist` 与 `/Applications` | 版本、单实例、两色无渐变、标准尺寸、签名和 plist 全部通过 | 通过 |
| 安装一致性 | 比较两个主二进制 SHA-256 | 均为 `2a86cb8b3858c332d0a7887f8ae1614f54fbbf279b18f638ba8487fc0b3881ee` | 通过 |
| 正式数据边界 | 安装前后及 UI 验收后检查正式历史与模型配置 | 未删除、未覆盖；历史文件仍为原 SHA-256 `318934867277beea51c64b9a6fd8a21461a7347cbfdd0adb80ceee45a430b751` | 通过 |

### UI 与视觉证据

- `mac-app/qa/native-installed-history-legacy-filtered-20260809.png`：正式安装版历史页为空，旧固定验收记录不可见。
- `mac-app/qa/finder-installed-app-icon-refreshed-20260809.png`：刷新系统图标缓存后，Finder 显示紫色声波与插入光标图标。
- `mac-app/qa/VoiceInputIcon-final-64.png` 与 `VoiceInputIcon-final-256.png`：小尺寸和标准预览。
- `mac-app/qa/VoiceInputIcon-imagegen-concept.png`：ImageGen 构图探索；最终交付图标按两色、无渐变约束重新精确绘制。

### 验收边界

正式应用当前显示“需要麦克风权限”。本轮没有代替用户接受系统麦克风权限弹框，因此没有宣称完成真实麦克风与云端服务的正向 E2E；动态结果工厂、改写失败降级和旧夹具隔离已由确定性核心测试覆盖。当前安装包已移除旧运行版本造成的固定结果来源，用户授权麦克风后仍需要一次真实语音冒烟测试来确认本机凭证、网络与云端协议的联合作用。

### 2026-08-09 打包后 Computer Use 复验

#### 运行元数据

- 输入：当前工作区 Release 源码、正式本地配置与只读历史；没有输入、输出或记录真实 API Key、音频、转写正文。
- App 产物：`mac-app/dist/VoiceInput.app`，`2504 KB`。
- ZIP 产物：`mac-app/dist/VoiceInput-0.1.1-arm64-20260809.zip`，`620 KB`。
- ZIP SHA-256：`863759790cf6802cecd84e0ffaf44e22508bd2cfdd98a9aabbc2c791ca95ced5`。
- App 主二进制 SHA-256：`2a86cb8b3858c332d0a7887f8ae1614f54fbbf279b18f638ba8487fc0b3881ee`，与 `/Applications/VoiceInput.app` 一致。
- 总退出状态：构建、发布门禁、核心测试、ZIP 完整性和单实例命令均为 `0`。

#### 命令与耗时

| 操作 | 期望输出 | 实际输出 | 耗时 | 结果 |
| --- | --- | --- | --- | --- |
| `./scripts/build-app.sh` | 生成签名后的 Release App | `Built: .../dist/VoiceInput.app`，包体 `2504 KB` | `1.29s` | 通过 |
| `./scripts/verify-release-app.sh` | 版本、单实例、图标与签名门禁通过 | 四项 UI-039 门禁均输出 `✓` | `0.08s` | 通过 |
| `swift run -c release VoiceInputCoreTests` | 核心回归全部通过 | `99 通过，0 失败` | `2.26s` | 通过 |
| `ditto -c -k ...` + `unzip -t` | ZIP 可完整解压 | `No errors detected in compressed data` | `<1s` | 通过 |

#### Computer Use 用例结果

| 用例 | Computer Use 输入与操作 | 期望输出 | 实际输出 | 耗时 | 结果 |
| --- | --- | --- | --- | --- | --- |
| UI-037 单实例 | 退出旧运行实例；启动刚生成的 `dist/VoiceInput.app`；随后分别请求打开 `/Applications` 与 `open -n dist`；再次读取窗口 | 最多 1 个进程、1 个主窗口 | 系统进程数 `1`；AX 树仅有 `0 标准窗口 声流, ID: main` | 主窗口复验约 `0.2s`，跨路径启动检查约 `2.4s` | 通过 |
| UI-038 固定历史隔离 | 点击边栏“历史”并读取页面 | 不出现旧固定正文，不改写正式历史 | 显示“还没有最近输入”；无固定正文；未点击“恢复演示内容” | `1.3s` | 通过 |
| UI-039 图标 | Computer Use 打开 Finder 的 `mac-app/dist` 图标视图 | App 使用紫色声波流入光标图标 | Finder 显示新图标，非通用 App 占位图标 | `1.8s` | 通过 |
| 设置与安全补充 | 点击“设置”并读取模型、密钥和权限状态 | 配置可见、密钥不泄露、不擅自授权麦克风 | 显示“配置完整”；API Key 仅为安全文本掩码；麦克风为“需要麦克风权限” | `0.8s` | 通过 |

Computer Use 主流程约 `5.8s`（首页 `1.7s`、历史 `1.3s`、设置 `0.8s`、Finder `1.8s`、重复启动后窗口复验 `0.2s`）。一次用 `/Applications` 路径定位正在运行的 `dist` 同 Bundle 实例时，Computer Use 返回 `Running application not found: com.panghu.voiceinput`；随后通过其运行应用列表确认只有一个 `com.panghu.voiceinput` 在运行，并用进程清单及 AX 窗口树完成交叉验证，该工具定位限制不影响应用验收结论。

#### 新鲜视觉证据

- `mac-app/qa/cu-packaged-home-20260809.png`：刚生成包的首页与单一主窗口。
- `mac-app/qa/cu-packaged-history-20260809.png`：历史空状态且无旧固定正文。
- `mac-app/qa/cu-packaged-settings-20260809.png`：双阶段模型配置完整，安全文本栏仅显示掩码。
- `mac-app/qa/cu-packaged-finder-icon-20260809.png`：Finder 图标视图显示最终紫色应用图标。
- `mac-app/qa/cu-packaged-single-window-20260809.png`：跨路径重复启动后的单窗口状态。

## 0. 2026-08-06 实时语音闭环修复

### 结论

本轮六项任务均已实现并通过本地自动化、Release 打包和 Computer Use UI 验收。固定结果的根因已确认并删除：`finishRecording()` 原先无视本次音频，延时后直接提交 `.completedPrototype`；当前链路改为“本次 PCM 音频 → ASR 增量/最终事件 → 可选语法校验与改写 → 新结果对象”。两次不同 QA 转写生成了不同 UUID、时间和正文。

真实云端正向语音 E2E 本轮未执行：验收机 TCC 显示麦克风未授权，测试没有代替用户接受系统权限弹框，也没有把真实 API Key 写入报告。WebSocket 事件、请求格式、结构化改写和降级逻辑已通过确定性测试，录音浮层的实时文字已通过隔离 QA 数据完成真实 UI 验收。

### 修复与验收结果

| 任务 | 实现 | 新鲜证据 | 结果 |
| --- | --- | --- | --- |
| 快捷键修改监听 | sheet 使用窗口级本地按键监视器；打开前注销旧 Carbon 快捷键，保存后立即注册新组合，取消恢复旧组合 | 输入 `Control + Option + 7` 后保存按钮由禁用变为可用；保存后页面和 Toast 显示新组合，注册未返回错误 | 通过 |
| 设置页浮窗常驻 | `ContentView` 仅在 `recorderState != .idle` 时渲染 `RecorderPanel`；阻塞态也会自动回到待命 | 待命设置页 AX 树无录音按钮/浮层；截图 `native-settings-no-overlay-20260806.png` | 通过 |
| 设置窗口单实例 | 主场景由 `WindowGroup` 改为 `Window(id: "main")` | 连续三次重新打开打包 App，Computer Use AX 树只有 1 个 `标准窗口 声流, ID: main` | 通过 |
| 语法输入验证 | 新增输入非空/长度/控制字符校验；改写请求包含语法开关、语义保护、个人词典和结构化语法结果 | UT-023、UT-025 全部通过；设置页显示并持久化“语法校验”开关 | 通过 |
| 浮窗实时 ASR 文字 | 设备音频转换为 PCM16/16 kHz；WebSocket 顺序发送 update/append/commit/finish；增量 `text + stash` 发布到浮层 | UT-022 通过；AX Help 与截图显示“这是本次 ASR 实时转写，不是固定内容” | 通过（云端正向待授权） |
| 最终内容固定 | 删除 `.completedPrototype` 运行路径，使用 `SpeechResultFactory` 创建本次结果；改写失败只降级到本次原声 | UT-024 通过；隔离历史 JSON 含 2 个不同 UUID、时间和正文，UI 可在两条记录间切换 | 通过 |

### 自动化与打包

| 门禁 | 命令/操作 | 实际结果 |
| --- | --- | --- |
| 预期失败 | 先加入 UT-022 至 UT-025，再运行核心测试 | 编译按预期失败，缺少 ASR 解析、改写请求、动态结果和语法偏好类型 |
| Swift 核心回归 | `swift run -c release VoiceInputCoreTests` | `74 通过，0 失败` |
| Web 原型回归 | `npm run test:ui` | `10 通过，0 失败` |
| Release 打包 | `./scripts/build-app.sh` | 构建、ad-hoc 签名、`codesign --verify` 与 `plutil -lint` 通过 |
| 包体 | `du -sk dist/VoiceInput.app` | `2248 KB`，低于 15 MB 门禁 |
| 固定数据扫描 | 扫描 `mac-app/Sources` | 无 `completedPrototype`，无 `WindowGroup(` |

### UI 证据

- `mac-app/qa/native-live-asr-overlay-20260806.png`：录音浮层展示本次实时转写。
- `mac-app/qa/native-settings-no-overlay-20260806.png`：待命设置页无底部浮窗，且可见语法校验设置。
- `mac-app/qa/native-shortcut-listening-20260806.png`：快捷键组合被捕获，保存按钮可用。
- `mac-app/qa/native-shortcut-saved-20260806.png`：隔离 UserDefaults 中保存新组合并得到成功反馈。
- `mac-app/qa/native-dynamic-results-20260806.png`：两条不同动态结果同时出现在历史记录中。

### 数据隔离与限制

- UI 验收使用 `--qa-model-config`、`--qa-history-file` 和 `--qa-defaults-suite VoiceInputQA.*`；测试快捷键和历史不覆盖正式用户数据。
- API Key 未写入截图正文、测试报告或命令输出。
- 精确临时目录的自动清理被本机安全钩子阻止，未绕过策略；目录只含两条无敏感 QA 历史文本，可由系统临时目录机制回收。
- 当前打包产物是本机开发用 ad-hoc 签名；Developer ID、公证和 App 图标仍属于此前发布门禁，不影响本轮六项功能验收。

## A. 2026-08-06 Release 打包验证（历史记录）

### 简要结论

当前版本能够生成、签名、压缩、解压并启动，核心测试 `57/57` 通过，三次进程出现时间均小于 `1s`。但完整发布门禁未通过：2026-08-05 新增的 `VoiceInputIcon.svg` / `VoiceInputIcon.png` 没有进入 App Bundle，`Info.plist` 也没有 `CFBundleIconFile`；产物当前只有 ad-hoc 签名，Gatekeeper `spctl` 判定为 `rejected`。因此本包可用于本机开发验收，不应作为对外发布包。

### 运行环境

- 系统：macOS `26.5.2`（Build `25F84`），Apple Silicon `arm64`。
- Swift：Apple Swift `6.3.3`，目标 `arm64-apple-macosx26.0`。
- Bundle：`com.panghu.voiceinput`，版本 `0.1.0 (1)`。

### 新鲜执行结果

| 门禁 | 输入与期望 | 实际输出 | 时长 | 结果 |
| --- | --- | --- | --- | --- |
| 核心测试 | `swift run -c release VoiceInputCoreTests`；全部通过 | `57 通过，0 失败`，覆盖 UT-013 至 UT-021 | 约 `3.5s` | 通过 |
| Release 构建 | `./scripts/build-app.sh`；生成有效 `.app` | `dist/VoiceInput.app`，Mach-O `arm64`，包体 `2104 KB` | 约 `1.9s` | 通过 |
| 本地签名 | `codesign --verify --deep --strict --verbose=2` | `valid on disk`，满足 Designated Requirement | `<1s` | 通过 |
| Bundle 元数据 | `plutil -lint`；Info.plist 合法 | `Info.plist: OK`，标识符与版本正确 | `<1s` | 通过 |
| 图标资源 | 图标应位于 `Contents/Resources` 且由 `CFBundleIconFile` 声明 | `Contents/Resources` 为空；`Info.plist` 无图标声明 | `<1s` | 失败 |
| 启动性能 | `./scripts/measure-launch.sh`；三次 `<1.0s` | `115ms`、`99ms`、`94ms` | 约 `3.5s` | 通过 |
| 真实窗口 | Computer Use 启动 `dist/VoiceInput.app`；主窗口 `<2s` 可读 | 读取到“声流”主窗口、五页导航、权限卡与待命浮层 | 约 `1.7s` | 通过 |
| ZIP 完整性 | `ditto -c -k` 后 `unzip -t` | 无压缩错误；解压后的 `.app` 再次通过 `codesign --verify` | `<1s` | 通过 |
| 外部分发 | `spctl --assess --type execute --verbose=4` | `rejected`；签名为 `adhoc`，无 TeamIdentifier / notarization | `<1s` | 失败 |

### 产物与证据

- App：`mac-app/dist/VoiceInput.app`。
- ZIP：`mac-app/dist/VoiceInput-0.1.0-arm64-20260806.zip`，`469315` bytes。
- ZIP SHA-256：`a75f05c54dd49ce83d16610ecbc39815ee2c201c8e09579afaddec70ebe1274a`。
- 启动截图：`mac-app/qa/package-validation-home-20260806.png`。
- 解压复验：`codesign --verify --deep --strict` 通过。

### 未通过项与下一步

1. 构建脚本需要把最终 `.icns` 复制到 `Contents/Resources`，并在 `Info.plist` 设置 `CFBundleIconFile`；当前 SVG/PNG 只是源资产，尚未成为 App 图标。
2. 对外分发需要配置 Developer ID Application 签名、时间戳和 Apple notarization；当前 ad-hoc 签名仅适合本机开发验证。
3. 本轮只执行打包验证，没有修改生产构建配置，因此未擅自把失败项改成通过；`INT-004` 的完整 UI-031 历史链路仍保持待验收。

## 1. 2026-08-05 最终输入历史修复

### 结论

最终输入结果未进入历史的问题已修复并安装。根因不是历史页渲染失败，而是完成链路始终复用启动演示对象：原生端 `finishRecording()` 把 `lastInput` 重新赋为 `.demo`，Web 原型只切换 `hasResult` 布尔值并继续读取固定文本；同时“完整本地历史”此前只有偏好开关，没有结果存储。

修复后每次成功完成都会创建独立 `InputHistoryEntry`，携带当前完成时间、轻量改写、原声转写和清理词；该对象先进入内存历史并置顶、跳转历史页，再按“完整本地历史”设置决定是否写入 `~/Library/Application Support/VoiceInput/input-history.json`。未开启留存或持久化失败时，结果只在当前会话保留 5 分钟；取消或失败不创建记录；撤销删除当前记录后选择下一条或回到空状态。

### 预期失败证据

- 原生新增 UT-021 后首次编译失败：`LocalInputHistoryStore`、`InputHistoryEntry` 尚不存在。
- Web 新增历史刷新断言后首次失败：应用不存在 `historyResult` 状态，仍使用 `hasResult` 和固定日期。

### 修复后验证

| 验证 | 实际结果 | 状态 |
| --- | --- | --- |
| `swift run -c release VoiceInputCoreTests` | `57 通过，0 失败`；UT-021 覆盖倒序恢复、正文、`0600/0700`、撤销后下一条 | 通过 |
| `npm run test:ui` | `10 通过，0 失败`；完成后创建新结果并使用当前时间 | 通过 |
| `npm run build` | Vite 构建成功，4570 个模块完成转换 | 通过 |
| `./scripts/build-app.sh` | Release App 构建成功，包体 `2104 KB`，Info.plist 校验通过 | 通过 |
| 安装一致性 | `dist` 与 `/Applications/VoiceInput.app` 主二进制 SHA-256 均为 `3eabfe3370f20414219b015383f7f176a12b757c46777e59e70e23e5eb4ea01c` | 通过 |
| 隔离进程 E2E | QA 完成生成 1 条专用结果；文件/目录为 `0600/0700`；退出并重启后仍恢复同一条正文 | 通过 |
| 正式数据边界 | 安装前正式历史文件不存在；验证只使用系统临时目录中的无敏感 QA 文件 | 通过 |
| UI-031 Computer Use | macOS 处于锁屏状态，系统拒绝读取应用窗口，尚未生成 `native-history-completion.png` | 阻塞 |

隔离 QA 文件保留在系统临时目录，由系统回收；安全策略阻止自动递归清理，本轮没有尝试绕过。正式模型配置和正式历史文件均未被读取或覆盖。

本轮修复的是“完成结果 → 历史”的数据与界面链路。当前录音完成内容仍来自原型处理结果，真实 ASR/改写推理链路不在本缺陷修复范围内，因此不宣称已经完成真实语音转写。

## 2. 结论

本轮三项修正均已通过：模型凭证不再调用 macOS Keychain，改为当前用户本地 JSON 配置；ASR 与改写两个阶段均提供真实连接验证；录音浮层使用固定共享网格并消除声纹越界。最新版已安装到 `/Applications/VoiceInput.app`。

正式安装版由 Computer Use 打开设置页，页面显示生产配置路径 `~/Library/Application Support/VoiceInput/model-config.json` 与两个“验证连接”入口；未出现 `voiceinput-keychain-probe`、钥匙串密码框或 SecurityAgent 窗口。当前生产配置文件不存在，未把任何 QA 测试密钥带入正式配置。

## 3. 自动化测试

### 核心逻辑

- 命令：`cd mac-app && swift run -c release VoiceInputCoreTests`
- 实际结果：`52 通过，0 失败`。
- 新增覆盖：
  - UT-017：本地 JSON 双阶段恢复、目录 `0700`、文件 `0600`、单阶段密钥移除互不影响。
  - UT-020：ASR WebSocket URL/模型参数/Bearer 认证；改写 `POST /chat/completions`、最小 token 请求、响应结构校验和错误脱敏。

### Release 构建与启动

- 命令：`cd mac-app && ./scripts/build-app.sh && ./scripts/measure-launch.sh`
- `codesign --verify --deep --strict`：通过。
- `plutil -lint`：`Info.plist: OK`。
- 包体：`1920 KB`，小于 `15 MB` 上限。
- 三次进程出现：`119 ms`、`98 ms`、`94 ms`，均小于 `1.0 s`。
- `dist/VoiceInput.app` 与 `/Applications/VoiceInput.app` 主二进制 SHA-256 一致。
- `otool -L` 未发现 `Security.framework` 依赖；源码扫描未发现 `SecItem`、`CredentialStore` 或 `qa-keychain` 调用。

## 4. Computer Use UI 验收

| 用例 | 输入与操作 | 实际输出 | 结果 |
| --- | --- | --- | --- |
| UI-029 本地配置保存 | 在隔离 QA 路径保存两个无敏感测试密钥并重启 | 配置完整恢复，安全字段只显示掩码；目录 `0700`、文件 `0600` | 通过 |
| UI-030 ASR 验证 | 点击“验证 ASR 连接” | 发起真实 WebSocket 握手，测试密钥返回“鉴权失败，请检查 API Key、地域和模型权限” | 通过 |
| UI-030 改写验证 | 点击“验证改写连接” | 发起真实 HTTP 请求，测试密钥返回同样的可行动鉴权错误 | 通过 |
| UI-030 结果失效 | ASR 验证失败后编辑 Base URL | ASR 独立回到“尚未验证”，改写结果不受影响 | 通过 |
| UI-030 浮层对齐 | 启动确定性 `--waveform-preview` | `410 × 89` 外框、14pt 水平边距与 136pt 尾部列稳定；声纹不越界，无退出按钮 | 通过 |
| 正式安装版 | 启动 `/Applications/VoiceInput.app` 并打开设置 | 显示本地配置路径和双阶段验证；无 Keychain 弹窗；运行 App 列表无 SecurityAgent/Keychain 项 | 通过 |

真实有效 API Key 未由用户提供，因此本轮没有宣称云端正向鉴权成功；负向链路已真实到达服务端并得到 401/403 类鉴权反馈，不是本地模拟结果。

## 5. 最终交付状态

- ASR：千问 3 ASR 实时，默认 `wss://dashscope.aliyuncs.com/api-ws/v1/realtime`。
- 改写：千问 Plus，默认 `https://dashscope.aliyuncs.com/compatible-mode/v1`。
- 正式配置：`~/Library/Application Support/VoiceInput/model-config.json`；保存后父目录 `0700`、文件 `0600`。
- API Key：正式配置未填写；不使用 Kchain 或 `UserDefaults`。
- 快捷键：`Control + Shift + Space`；触发方式为按住说话。
- 录音浮层：待命、监听、模型处理复用同一外框和栅格；浮层不显示模型配置或处理阶段说明。

## 6. 视觉证据

- `mac-app/qa/native-installed-final.png`：正式安装版设置页，生产配置为空且无 Keychain 弹窗。
- `mac-app/qa/native-model-validation.png`：隔离 QA 配置、双阶段真实验证与可行动错误。
- `mac-app/qa/native-recorder-aligned.png`：最新版录音浮层共享网格和声纹边界。

## 7. 数据与恢复边界

QA 使用的两个字符串是专用假密钥，不具备任何访问能力；隔离在系统临时目录，不进入正式配置或 `UserDefaults`。此前误创建的生产测试配置已移动到废纸篓，正式生产配置保持不存在。系统安全策略阻止了自动移动最后一个临时 QA 目录到废纸篓，因此该目录仍只包含无敏感假值，可由系统临时目录清理机制回收，不影响正式 App。

若用户填写真实密钥，密钥会以明文 JSON 形式保存在仅当前用户可读的 `0600` 文件中；这是按本轮要求替换 Keychain 后的明确安全取舍。需要更高保护等级时，应重新引入由用户明确授权的安全存储方案。
