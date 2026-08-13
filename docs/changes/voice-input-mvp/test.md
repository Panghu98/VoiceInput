---
change_id: voice-input-mvp
requirements:
  - REQ-001
  - REQ-002
  - REQ-013
  - REQ-014
  - REQ-015
  - REQ-016
  - REQ-017
  - REQ-018
  - REQ-019
  - REQ-020
  - REQ-021
  - REQ-022
  - REQ-023
  - REQ-024
  - REQ-025
  - REQ-026
  - REQ-027
  - REQ-028
  - REQ-029
  - REQ-030
  - REQ-031
  - REQ-032
  - REQ-033
  - REQ-034
  - REQ-035
  - REQ-036
  - REQ-037
  - REQ-038
  - REQ-039
  - REQ-040
  - REQ-041
  - REQ-042
status: 已批准
updated_at: 2026-08-11
---

# 声流原生 macOS App 测试设计

## 1. 范围与环境

- 测试对象：`mac-app/` 原生 SwiftUI App、系统服务适配层和构建产物。
- 验收环境：当前 Apple Silicon macOS 26.5.2、Swift 6.3.3、Command Line Tools。
- 外部边界：TCC 麦克风状态与 `SMAppService` 使用真实系统状态；单元测试用可控假实现覆盖所有分支。
- 本轮验证模型连接请求与失败反馈，不使用用户真实密钥；辅助功能文本注入和 App Store 分发签名仍不在范围内。

## 2. 需求追踪

| 需求 | 风险 | 用例 |
| --- | --- | --- |
| REQ-001、REQ-016 | 未授权仍进入录音、启动时无解释弹框 | UT-016、UI-023 |
| REQ-002、REQ-014 | 快捷键保存后未重注册或两种模式行为错误 | UT-014、UI-024 |
| REQ-013 | 两个模型互相覆盖、保存后未持久化 | UT-013、UI-021 |
| REQ-015 | 开关只改本地状态、真实注册失败被隐藏 | UT-015、UI-022 |
| REQ-017 | 包体过大、启动等待网络、窗口不可及时交互 | UI-025、UI-026 |
| REQ-018 | 原生只还原部分页面、操作不持久化或跨页丢失录音浮层 | UT-018、UI-027 |
| REQ-019 | 声纹是固定装饰、音量高低无法区分或上次数据残留 | UT-019、UI-028 |
| REQ-020 | 配置文件权限错误、保存触发 Keychain、验证未发请求或阶段状态互相覆盖 | UT-017、UT-020、UI-029、UI-030 |
| REQ-021 | 成功结果仍是固定演示文本、未进入历史、重启策略错误或撤销误删 | UT-021、UI-031 |

## 3. 单元测试

### UT-013 双模型配置独立保存

- 目标：证明 ASR 与改写模型分别校验和持久化。
- 前置：空的临时 `UserDefaults` suite。
- 步骤：只修改 ASR 并保存，再只修改改写并保存，重新加载。
- 期望：另一阶段值不变；无效模型 ID 回退默认值。
- 自动化：`swift run VoiceInputCoreTests`，用例输出包含 `UT-013`。

### UT-014 快捷键模式状态机

- 目标：证明 `hold` 按下开始/释放结束，`toggle` 两次按下切换。
- 期望：重复按键不重复启动；录音中取消回到待命。
- 自动化：`swift run VoiceInputCoreTests`，用例输出包含 `UT-014`。

### UT-015 登录项状态映射

- 目标：证明 `enabled`、`notRegistered`、`requiresApproval` 和错误正确映射到 UI 状态。
- 期望：错误时不显示已开启；需确认时暴露系统设置动作；首次 `notFound` 按未注册显示，实际注册结果仍以再次读取的系统状态为准。
- 自动化：`swift run VoiceInputCoreTests`，用例输出包含 `UT-015`。

### UT-016 麦克风权限门禁

- 目标：证明只有 `authorized` 可以开始录音。
- 步骤：分别输入未决定、已拒绝、受限制、已授权状态。
- 期望：前三者返回具体下一步且不调用录音器；已授权调用一次录音器。
- 自动化：`swift run VoiceInputCoreTests`，用例输出包含 `UT-016`。

### UT-017 本地模型配置文件与 URL 校验

- 目标：证明两阶段模型、`Base URL` 与 API Key 原子写入独立 JSON 文件，只接受 `https` / `wss`，并使用 `0600` 权限。
- 步骤：向临时路径保存完整配置、重新加载、检查 JSON 字段与 POSIX 权限，再尝试 `http` / 相对路径。
- 期望：两个阶段完整恢复且互不覆盖；非法 URL 被拒绝；目录为 `0700`、文件为 `0600`；公开偏好和 Keychain 均不参与。
- 自动化：`swift run VoiceInputCoreTests`，用例输出包含 `UT-017`。

### UT-020 模型验证请求构造与结果隔离

- 目标：证明 ASR 验证使用带模型参数与 Bearer Token 的 WebSocket 握手，改写验证使用最小 `chat/completions` 请求，且错误信息不泄露密钥。
- 步骤：为两个阶段构造请求并检查 URL、方法、请求头和最小请求体；输入 401、403、超时和网络错误。
- 期望：两个阶段协议正确；错误映射可行动且不包含 API Key；任一阶段结果不修改另一阶段。
- 自动化：`swift run VoiceInputCoreTests`，用例输出包含 `UT-020`。

### UT-018 原型功能偏好持久化

- 目标：证明输出模式、个人词典和完整历史开关独立保存。
- 步骤：切换到原声转写、添加/删除词条、开启完整历史并重新加载。
- 期望：有效值保持；空白和重复词条被拒绝；删除不影响其他偏好。
- 自动化：`swift run VoiceInputCoreTests`，用例输出包含 `UT-018`。

### UT-019 音量归一化与声纹缓冲

- 目标：证明音量越高映射值越高，声纹按时间滚动且重置后无残留。
- 步骤：输入静音、低、中、高 RMS 和超过容量的连续样本。
- 期望：输出均为 `0...1`，严格保持代表性音量顺序；缓冲只保留最近样本；`reset()` 恢复低基线。
- 自动化：`swift run VoiceInputCoreTests`，用例输出包含 `UT-019`。

### UT-021 本地历史记录存储

- 目标：证明成功结果按时间倒序保存、重启恢复、撤销后回到下一条，且本地文件权限为 `0600`。
- 步骤：使用临时 `input-history.json` 追加两条不同结果，重新创建 Store 读取，移除最新记录，再验证剩余记录；另验证关闭完整历史时调用方不写文件。
- 期望：最新结果排第一，正文和时间无丢失；移除只影响指定记录；目录 `0700`、文件 `0600`。
- 自动化：`swift run -c release VoiceInputCoreTests`，用例输出包含 `UT-021`。

## 4. 构建与性能测试

### UI-026 Release App 产物

- 命令：`mac-app/scripts/build-app.sh`。
- 期望：生成 `mac-app/dist/VoiceInput.app`；可执行文件、`Info.plist` 和临时签名有效；`du -sm` 小于 `15MB`。
- 证据：命令输出、`codesign --verify --deep --strict`、`plutil -p`。

### UI-025 快速启动

- 前置：关闭所有 `VoiceInput` 进程。
- 步骤：连续三次执行 `open -na mac-app/dist/VoiceInput.app`，记录进程出现时间；每次用 Computer Use 读取主窗口并确认“声流”与权限卡可交互，再关闭 App。
- 期望：每次进程出现 `<1.0s`，主窗口可交互 `<2.0s`；启动不等待网络或麦克风结果。
- 证据：三次时间记录与首次窗口截图。

## 5. Computer Use UI 验收

### UI-021 双模型配置

- 操作：启动真实 App → 设置 → 分别修改 ASR 和改写模型 → 保存 → 切换页面再返回。
- 检查点：两个阶段均显示供应商、名称和模型 ID；修改其中一个不改变另一个；保存反馈可见；录音面板不出现模型信息。

### UI-022 开机自启

- 操作：设置 → 切换“开机时自动启动” → 读取最新页面状态。
- 检查点：开关与系统真实状态一致；若出现“需要在系统设置中确认”，入口可见；不得显示虚假成功。
- 清理：验收结束恢复到进入测试前的登录项状态。

### UI-023 麦克风未授权提醒

- 操作：启动 App → 查看主页权限卡 → 在未授权状态尝试录音入口。
- 检查点：明确显示当前状态与用途；录音不可启动；未决定提供“授权麦克风”，已拒绝提供“打开系统设置”。验收不代替用户点击系统“允许”。

### UI-024 快捷键设置

- 操作：设置 → 更改快捷键 → 输入有效组合 → 保存 → 切换触发方式。
- 检查点：当前组合键与模式同步到主页/录音面板；`Esc` 取消不改原值；仅修饰键不可保存。

### UI-027 原型功能完整还原

- 操作：启动真实 App → 依次打开主页、模式、词典、设置、历史 → 切换模式 → 添加/删除测试词条 → 切换本地历史 → 在历史执行原声/改写切换、复制、展开、撤销和恢复演示。
- 检查点：五页都存在且操作产生可见反馈；录音浮层跨页保持可见；重启后模式、词典、历史开关保持。
- 清理：删除测试词条、恢复轻量改写与本地历史关闭。
- 证据：`mac-app/qa/native-five-pages-*.jpeg` 和 Computer Use 可访问性树。

### UI-028 动态声纹

- 操作：在已授权真实麦克风或确定性声纹验收模式下开始录音，依次输入低、中、高音量样本并读取录音浮层。
- 检查点：同一帧中柱高不同；高音量样本产生更高柱；连续帧从右向左更新；结束后重新进入不保留旧波形。
- 证据：至少两张不同音量时刻截图和 UT-019 数值序列。

### UI-029 本地模型配置文件

- 操作：以 `--qa-model-config <临时 JSON 路径>` 启动 App → 设置 → 分别修改两个 `Base URL` → 使用无敏感测试 Key 保存 → 检查文件权限与内容 → 使用同一路径重启 → 返回设置 → 依次移除两个测试 Key → 删除临时目录。
- 检查点：无效 URL 被阻止；重启后模型、URL 与“已保存到本地配置”保持，安全输入框不明文回显；两个阶段互不覆盖；全程没有 Keychain 弹窗；录音浮层不出现连接信息。
- 约束：不得使用用户真实密钥，不得在截图、可访问性树、日志或报告中保存测试值。
- 清理：移除测试 Key，恢复默认 URL。
- 证据：`mac-app/qa/native-model-local-config.png`、重启前后可访问性树、临时文件权限与清理结果。

### UI-030 模型验证与浮层对齐

- 操作：在两个阶段分别点击“验证连接”，观察验证中和结果态；再启动确定性声纹预览并截取录音浮层。
- 检查点：两个阶段独立显示验证结果，失败可重试且不泄露密钥；录音浮层主区与底部区左右边距一致，图标、文字、声纹和时间列在各状态中不跳动。
- 证据：`mac-app/qa/native-model-validation.png`、`mac-app/qa/native-recorder-aligned.png` 与 Computer Use 可访问性树。

### UI-031 输入完成后进入历史

- 操作：以 `--qa-history-file <临时 JSON>` 和确定性完成结果启动 App → 读取历史页 → 重启同一路径 → 撤销最新记录。
- 检查点：首次完成后页面显示本次专用文本与当前时间，不显示启动演示文本；开启持久化夹具后重启仍存在；最新记录置顶；撤销后显示下一条或空状态。
- 约束：只使用无敏感 QA 文本，不读取或覆盖用户正式历史文件。
- 证据：`mac-app/qa/native-history-completion.png`、可访问性树和临时文件权限。

## 6. 夹具、清理与证据

- 单元测试使用独立 `UserDefaults` suite，测试结束删除 suite。
- UI 验收记录进入前的登录项状态并在结束时恢复。
- 本地配置 UI 验收只使用无敏感测试值，结束时删除临时 JSON 和目录；不得读取或覆盖用户正式配置文件。
- 不重置或绕过 TCC；只读取真实麦克风状态，不在未获用户确认时接受系统权限弹框。
- 保留构建输出、测试输出、性能记录和 Computer Use 截图到 `mac-app/qa/`。

## 7. 批准

| 项目 | 状态 |
| --- | --- |
| 文档状态 | 已批准 |
| 评审人 | 用户 |
| 批准日期 | 2026-08-04 |

## 8. 2026-08-06 新增回归

- `UT-022` 解析 ASR 增量、完成、结束与脱敏错误事件；增量 `text + stash` 可展示。
- `UT-023` 改写请求包含本次原声、语法开关和语义保护约束；解析结构化结果，非法/空输入被拒绝。
- `UT-024` 用两个不同 ASR 文本生成两个不同 ID、时间与正文；改写失败只降级为对应原声。
- `UT-025` 语法校验偏好可独立持久化，既不覆盖模式也不覆盖历史开关。
- `UI-032` 打开快捷键 sheet，输入新组合并保存；立即验证新组合触发、旧组合失效；再次打开后 `Esc` 取消并恢复。
- `UI-033` 未录音时设置页无浮层；确定性录音模式下浮层出现并显示实时文字，结束后隐藏。
- `UI-034` 连续点击菜单栏“打开声流”三次，通过可访问性窗口树确认只有一个主窗口。
- `UI-035` 使用两个隔离 QA 转写完成两次处理，历史正文不同且均非固定演示文案。

证据必须包含 Release 核心测试输出、`.app` 打包结果、Computer Use 可访问性树和当前页面截图；不使用真实 API Key，不读取正式历史文件。

## 9. 2026-08-07 新增回归

- `UT-027` 输入 Qwen3 旧 `/api-ws/v1/inference` 地址时，请求构造器仅将路径迁移为 `/api-ws/v1/realtime`，保留 host，追加 `model` 查询项，并带 `OpenAI-Beta: realtime=v1`。解析器必须识别 `session.created`、`session.updated`、增量、完成、结束和错误事件。
- `UT-028` 向临时路径写入包含测试 API Key、Authorization 和转写正文的诊断元数据，期望目录/文件权限为 `0700/0600`，日志中只出现 `<redacted>` 而不出现敏感值；超过门限后产生一份轮转文件。
- `UI-036` 打开设置页，检查“诊断日志”路径、隐私说明和 Finder 入口；执行一次失败的录音链路后，日志文件可定位且不包含密钥或转写正文。

## 10. 2026-08-09 新增回归

- `UT-029` 构造一条已知旧版固定验收记录和一条普通真实记录，调用 `LegacySyntheticHistoryPolicy.visibleEntries(_:)`；期望只返回普通记录，输入数组与临时历史文件内容均不改变。
- `UI-037` 构建发布包后检查 `LSMultipleInstancesProhibited=true`。关闭所有测试实例，先打开 `dist`，再分别打开 `/Applications` 与执行 `open -n`；期望最多一个 `VoiceInput` 进程和一个主窗口，第二次请求激活既有实例。
- `UI-038` 使用 `--qa-history-file <临时 JSON>` 启动 App，文件同时包含已知固定验收记录和普通记录；期望历史页只显示普通记录，启动前后 SHA-256 一致。测试不得读取、覆盖或清理用户正式历史文件。
- `UI-039` 执行 `scripts/verify-release-app.sh`；期望 `CFBundleShortVersionString=0.1.1`、`CFBundleVersion=2`、`CFBundleIconFile=VoiceInput.icns`、图标资源存在且含 `16/32/128/256/512/1024` 像素表示，64px 预览的主体清晰。安装后再比较 `dist` 与 `/Applications` 主二进制 SHA-256。

## 11. 2026-08-09 Qwen-ASR Text Frame 回归

- `UT-030` `QwenRealtimeASRMessageBuilder` 的四类事件返回 UTF-8 `String`；反序列化后字段正确，`session.update.session` 不含 `modalities`。发送层只接受文本消息，避免 JSON 重新包装为 `.data`。
- `UT-031` 会话验证门禁收到 `session.created` 时保持等待，收到 `session.updated` 才成功；收到服务端 `error` 或关闭事件时失败，不能把 WebSocket Upgrade 当成最终成功。
- `API-001` 执行 `swift scripts/verify-asr-realtime-protocol.swift --config <model-config.json>`。输入为当前已配置 ASR 端点和凭证；期望依次观察 `session.created`、`session.updated`、`session.finished`，所有客户端事件使用 Text Frame，总耗时与退出状态被记录，输出不得包含 API Key、音频或正文。
- `UI-040` 构建并安装 `0.1.2 (3)` 后，用真实 App 开始并结束一次语音输入。期望不再出现“Socket未连接”，诊断日志按顺序包含 `websocket.opened → session.created → session.updated → session.finished`；若真实音频或外部服务阻塞后续结果，必须记录实际阶段，不得用确定性夹具冒充。

## 12. 2026-08-09 跨应用写入与 Fn 快捷键回归

### 依赖矩阵

| 外部边界 | 用例 | 环境与权限 | 敏感性 | 副作用与清理 |
| --- | --- | --- | --- | --- |
| macOS Accessibility / TCC | UI-041、UI-042 | 当前用户会话；`VoiceInput.app` 获得辅助功能权限 | 不读取目标正文；不记录授权数据库 | 不自动接受或撤销授权；验收后保留用户原状态 |
| 外部文本应用与系统剪贴板 | UI-042 | TextEdit 或用户指定 IM 的普通文本框；物理 Fn 键盘 | 只使用固定无敏感验收文本 | 验收后关闭未保存测试文档；剪贴板由用户按需恢复 |

- `UT-032` 使用全新隔离 `UserDefaults`，期望 `ShortcutConfiguration.default` 为单独 Fn，普通组合配置仍不被误判；验证 `CrossApplicationTextInsertionOutcome.inserted`、`.pasted` 与 `.copiedToClipboard` 的“已写入/需手动粘贴”语义互斥。自动化入口：`swift run --package-path mac-app -c release VoiceInputCoreTests`。
- `UI-041` 用全新 `--qa-defaults-suite VoiceInputQA.<UUID>` 启动真实 Release App，打开设置页。期望快捷键显示 `Fn`，权限分组同时显示麦克风和辅助功能真实状态；未授权时入口可见且不伪报成功，已授权时显示“可监听 Fn 并写入其他应用”。截图保存为 `mac-app/qa/native-global-fn-settings-20260809.png`，在 `test-report.md` 对应用例处内联渲染。
- `UI-042` 在已授予麦克风、辅助功能且已有可用模型配置的正式 App 中，先聚焦 TextEdit 或用户指定 IM 的普通文本框，使用物理 Fn 完成一段固定无敏感短句；期望声流不激活主窗口，按下/释放分别开始/结束，最终文本进入原文本框。随后在录音期间关闭目标应用，期望结果完整留在剪贴板并显示降级提示；在安全文本框触发时不得启动麦克风。记录目标应用、物理按键、实际正文是否匹配、各阶段耗时和退出状态，截图保存为 `mac-app/qa/native-cross-app-input-20260809.png` 并在报告内联。若用户未授权 TCC、Computer Use 不能发送物理 Fn 或环境不允许真实麦克风输入，结果必须记为“阻塞”，不得以组合键或 QA 夹具替代。

本轮不新增云端模型端点；继续使用 API-001 的现有配置门禁。设计已由用户本轮明确实现指令批准。

## 13. 2026-08-10 跨应用录音状态浮层回归

### 外部依赖矩阵

| 外部边界 | 用例与用途 | 环境、数据与权限 | 变量与敏感性 | 副作用与清理 |
| --- | --- | --- | --- | --- |
| macOS WindowServer、Spaces 与 `NSPanel` | UI-043；验证后台 App 的独立浮层真实可见、层级和焦点 | 当前已登录图形会话；不需要麦克风、辅助功能或自动化 TCC 授权 | 无环境变量；不使用密钥、音频、转写或用户正文 | 结束 QA VoiceInput 进程并恢复正常安装实例；不修改系统窗口设置 |
| TextEdit 普通窗口 | UI-043；作为真实前台外部应用和焦点载体 | 新建空白未保存文档；只使用固定无敏感 QA 文案 | 无变量、无敏感内容 | 关闭空白测试文档，不读取、覆盖或保存用户文档 |

- `UI-043` 先安装本轮 Release App，以全新 `--qa-defaults-suite VoiceInputQA.<UUID>`、`--waveform-preview` 与固定无敏感 `--qa-live-transcript` 启动。将 TextEdit 空白文档置于前台并保持文本区焦点；期望 Accessibility 窗口树同时识别独立“声流录音状态”面板，屏幕底部可见“正在听”，TextEdit 仍为前台且声流主窗口没有被带到前面。结束确定性预览后期望面板隐藏。修复前先记录“只有主窗口内 Overlay，TextEdit 前台不可见”的预期失败；修复后截图保存为 `mac-app/qa/native-global-recorder-overlay-20260810.png`，并在 `test-report.md` 使用相对 Markdown 图片内联。
- `UI-043` 的真实门禁是 WindowServer 与 Computer Use 观察结果；SwiftUI 静态树、编译通过或 Mock 窗口不能替代。若 Computer Use、真实图形会话或截图不可用，结果记为“阻塞”。全屏或多 Space 可见性若本轮无法安全自动化，明确记为“未覆盖”并保留人工门禁。

本轮不访问云端模型、麦克风、数据库或用户正式历史；确定性声纹模式只驱动现有 UI 状态，不冒充真实语音 E2E。设计由用户本轮明确实现要求批准。

## 14. 2026-08-10 版本展示与强制打包回归

### 外部依赖矩阵

| 外部边界 | 用例与用途 | 环境、数据与权限 | 变量与敏感性 | 副作用与清理 |
| --- | --- | --- | --- | --- |
| macOS Bundle / LaunchServices | UI-044；验证真实安装包元数据与设置页版本 | 当前已登录图形会话；`/Applications` 可写；无需 TCC 授权 | 无账号、端点或环境变量；不含密钥、音频或正文 | 用本轮 `0.1.5 (6)` 覆盖旧 App，并将新版本作为期望交付保留 |
| ZIP 与本地文件系统 | UI-044；验证版本化压缩包与 App 一致性 | `mac-app/dist/`；本地磁盘空间充足 | 无敏感变量 | 保留本轮 ZIP；旧版本产物不作为验收输入 |

- `UT-033` 使用包含完整版本字段、缺失构建号和空字典三组输入验证 `ApplicationVersion`；期望分别得到 `0.1.5 (6)`、`0.1.5` 和“开发构建”，可访问性描述不得为空。自动化入口：`swift run --package-path mac-app -c release VoiceInputCoreTests`。
- `UI-044` 构建并安装 `0.1.5 (6)` 后，用真实 `/Applications/VoiceInput.app` 打开设置页；期望“系统”分组显示“版本 0.1.5 (6)”。同时执行发布验证脚本、ZIP 完整性检查，并比较源码、`dist`、安装包、设置页和 ZIP 文件名；截图保存为 `mac-app/qa/native-settings-version-20260811.png` 并在 `test-report.md` 内联。
- UI-044 不访问模型服务或修改 TCC；Computer Use 只点击“设置”导航并读取版本。若真实图形会话或截图不可用，UI 结果记为“阻塞”，但不得因此跳过打包、安装和静态版本一致性门禁。

本节由用户本轮明确实现和持久化规则的要求批准。

## 15. 2026-08-11 自动化模拟、当前输入框与 Fn Toggle 回归

### 依赖矩阵

| 外部边界 | 用例与用途 | 环境、数据与权限 | 变量与敏感性 | 副作用、清理与确认状态 |
| --- | --- | --- | --- | --- |
| macOS WindowServer / LaunchServices | UI-045；正式包自动经历录音、处理、完成并显示浮层 | 当前已登录图形会话；无需麦克风、模型或 TCC | 无环境变量；固定文本“自动化模拟输入验收”，不得落日志 | 结束隔离 QA 实例并恢复正式实例；环境已确认 |
| macOS Accessibility / TCC | UI-046、UI-047；写入当前 TextEdit 与物理 Fn | 最终 `/Applications/VoiceInput.app` 必须获辅助功能权限 | 不读取目标正文；无密钥或变量 | 不自动接受/撤销权限；当前无有效签名身份，未授权则阻塞 |
| TextEdit 普通文本区 | UI-046；当前焦点写入 | 新建空白未保存文档，目标 bundle id `com.apple.TextEdit` | 只写固定无敏感验收文本 | 截图后关闭且不保存；已确认 |
| 物理 Fn/Globe 键盘 | UI-047；真实全局监听 | 用户物理键盘与辅助功能授权 | 无变量、无敏感内容 | Computer Use 不能生成系统级 Fn；无人手动按键时阻塞 |
| Bundle、ZIP 与本地文件系统 | UI-048；版本、打包、安装一致性 | `mac-app/dist`、`/Applications` | 无敏感变量 | 保留 `0.1.6 (7)` App/ZIP；已确认 |

### 单元测试

- `UT-034` 解析 `QASimulatedInputConfiguration`：隔离 `VoiceInputQA.*` + 非空文本成功；缺隔离域、空文本或非法延迟被拒绝/降级；目标 bundle id 和延迟可恢复。入口：`swift run --package-path mac-app -c release VoiceInputCoreTests`。
- `UT-035` 验证 `CompletionTextInputTargetPolicy`：当前普通目标优先、当前安全字段禁止写入、当前不可用时回退开始目标、两者不可用走剪贴板。
- `UT-036` 验证单独 Fn 的有效模式固定 `.toggle`，`pressed → released → pressed` 得到 `start → none → stop`；全新触发方式默认 `.toggle`，普通组合仍尊重 `.hold`。

### UI 与真实边界

- `UI-045` 用正式安装包和全新 `VoiceInputQA.<UUID>` 启动 `--qa-simulated-input '自动化模拟输入验收' --qa-simulation-delay-ms 4000`。Computer Use 观察独立浮层“正在听”，等待后确认无需麦克风/云端即可进入完成态并隐藏；截图保存 `mac-app/qa/native-qa-simulated-input-20260811.png`，报告中内联。
- `UI-046` 先聚焦 TextEdit 空白文本区，再以 `--qa-target-bundle-id com.apple.TextEdit` 运行同一模拟。辅助功能已授权时，期望正文精确出现一次且光标仍在当前文本区；未授权时检查剪贴板降级与真实权限状态，并将自动写入结果记为阻塞，不得手工粘贴后宣称通过。截图保存 `mac-app/qa/native-current-input-insertion-20260811.png`。
- `UI-047` 正式安装包设置页必须显示 `Fn`、有效触发方式“按键切换”和“Fn 固定为按一次开始、再按一次结束”。物理边界需要用户在外部普通输入框按 Fn 两次；释放后仍录音，第二次按下才处理。若 TCC 或物理输入不可用，物理部分记为阻塞，但 UT-036 和设置页不能省略。截图保存 `mac-app/qa/native-fn-toggle-settings-20260811.png`。
- `UI-048` 完成 `0.1.6 (7)` 核心、Release、`verify-release-app.sh`、ZIP `unzip -t`、`dist`/安装包主二进制 SHA-256 和真实设置页版本门禁；设置页截图可与 UI-047 合并，但必须在报告中同时映射两个用例。

### 约束、证据与清理

- 模拟用例证明确定性 App 内链路，不冒充云端 ASR/改写或物理 Fn 通过；真实系统边界单独给结果。
- Computer Use 截图不得包含 API Key、音频、用户正文或正式历史；TextEdit 只含固定 QA 文本。
- 执行开始后把每个用例的输入、预期、实际、耗时、退出状态、权限状态和清理结果写入 `test-report.md`，并以内联相对路径渲染截图。

本节由用户 2026-08-11 的明确实现要求批准。

## 16. 2026-08-11 本地稳定代码签名回归

### 外部依赖矩阵

| 外部边界 | 用例与用途 | 环境、身份与权限 | 变量与敏感性 | 副作用、清理与确认状态 |
| --- | --- | --- | --- | --- |
| macOS 登录钥匙串 / codesign | UT-037、UI-049；解析真实代码签名身份并签署 Release App | 当前用户登录钥匙串；有效身份 `VoiceInput Local Code Signing`，指纹 `FE7688B684C2E685DAA36055866EDA1B40526879` | 可选 `VOICEINPUT_SIGNING_IDENTITY`；身份名称和证书指纹非秘密，绝不导出私钥或口令 | 只读身份列表并调用私钥签名；不修改钥匙串、证书信任或 TCC；身份已由用户确认 |
| macOS Accessibility / TCC | UI-049；确认稳定身份迁移后的真实授权状态 | `/Applications/VoiceInput.app`；授权必须由用户在系统设置中决定 | 无变量；不读取 TCC 数据库 | 不自动接受、删除或重置授权；首次迁移仍需一次授权时记为阻塞 |
| Bundle、ZIP、LaunchServices 与本地文件系统 | UI-050；版本与安装一致性 | `mac-app/dist`、`/Applications`；当前用户可写 | 无账号、密钥、音频或正文 | 保留 `0.1.7 (8)` App/ZIP；旧 ZIP 不作为验收输入 |

### 自动化与真实边界

- `UT-037` 执行 `mac-app/scripts/test-signing-policy.sh`，验证 ad-hoc、本地自签名和 Developer ID 的时间戳策略；默认身份可从真实登录钥匙串解析；显式指定不存在身份必须非零退出且不得回退到 `-`。
- `UI-049` 记录旧 `0.1.6 (7)` 为 `Signature=adhoc` 且指定要求包含 `cdhash` 的预期失败基线；构建 `0.1.7 (8)` 后要求 `Authority=VoiceInput Local Code Signing`、不是 ad-hoc、`codesign --verify --deep --strict` 通过且指定要求不包含 `cdhash`。对 `dist` 与安装包分别执行同一检查。
- `UI-050` 执行核心测试、Release 构建、发布包验证、ZIP 完整性、源码/`dist`/安装版本和主二进制 SHA-256 一致性检查；用真实安装包设置页确认 `0.1.7 (8)`，截图保存为 `mac-app/qa/native-stable-signing-version-20260811.png` 并在报告中以内联相对路径渲染。
- `UI-051` 用户先对稳定签名的 `0.1.7 (8)` 完成一次辅助功能授权；随后发布一个仍由同一身份和 Bundle 标识签名、但 CDHash 不同的新版本。安装后不再次修改系统设置，期望 App 直接显示辅助功能可用，并用模拟输入把固定无敏感文本写入当前 TextEdit。未完成首次用户授权前，本用例保持阻塞。

### 失败、恢复与限制

- 签名身份缺失或签名命令失败时，构建必须在替换 `dist/VoiceInput.app` 前退出；报告实际错误与退出状态，不得使用 ad-hoc 冒充通过。
- 从旧 ad-hoc 迁移到新稳定身份后，辅助功能正向状态若仍未授权，记录为“一次性迁移授权待用户完成”；不得修改系统授权数据库。稳定继承只能由后续使用同一身份的另一版本真实复验。
- 本地自签名验收不代表 Apple Developer Program、Developer ID、公证、Gatekeeper 外部分发或其他 Mac 可用。

本节由用户完成稳定身份创建后“继续执行”的明确指令批准。

## 17. 2026-08-11 千问改写关闭思考模式回归

### 外部依赖矩阵

| 外部边界 | 用例与用途 | 环境、端点、账号与权限 | 变量与敏感性 | 副作用、清理与确认状态 |
| --- | --- | --- | --- | --- |
| 阿里云百炼 `qwen-plus` | API-002；验证正式改写请求关闭思考且结构化返回可解析 | 当前本机模型配置；北京地域 HTTPS `compatible-mode/v1`；已配置有效 API Key 与模型权限 | 配置文件中的 API Key 敏感；`.env.integration.local` 中 `VOICEINPUT_INTEGRATION_TEXT` 与 `VOICEINPUT_INTEGRATION_PROTECTED_TOKENS` 不跟踪；输出不含正文 | 单次只读推理，无远端持久化写入或清理对象；产生极少量 token 费用；用户已明确要求继续执行 |
| macOS Bundle、ZIP、签名与 LaunchServices | UI-052；版本、打包、安装和真实设置页一致性 | 当前有效 `VoiceInput Local Code Signing`；`mac-app/dist` 与 `/Applications` 可写 | 无新增秘密 | 保留 `0.1.8 (9)` App/ZIP 作为交付；不修改 TCC |

### 自动化与真实边界

- `UT-038` 反序列化 `RewriteRequestBuilder.request` 与 `ModelValidationRequestBuilder.rewriteRequest` 的 HTTP body；期望顶层 `enable_thinking` 存在、类型为 `Bool` 且值为 `false`，正式改写继续包含 `temperature=0`、`response_format.type=json_object`，连接验证继续包含 `max_tokens=1`。入口：`swift run --package-path mac-app -c release VoiceInputCoreTests`。
- `API-002` 执行 `swift run --package-path mac-app -c release VoiceInputRewriteIntegrationTests -- --config <model-config.json> --env .env.integration.local`。测试入口必须复用生产请求构造与响应解析；期望 HTTP 2xx、`rewritten_text` 非空、`removed_tokens` / `grammar_valid` / `grammar_issues` 类型正确、所有保护词保留，且 `reasoning_content` 为空、`reasoning_tokens` 缺失或为 `0`。输出只记录字符数、字段/约束布尔值、HTTP 状态、耗时和退出状态。
- `UI-052` 完成核心测试、真实 API-002、Release 构建、`verify-release-app.sh`、ZIP 完整性、源码/`dist`/安装版本和主二进制 SHA-256 一致性检查；用真实安装包设置页确认 `0.1.8 (9)`，截图保存为 `mac-app/qa/native-qwen-non-thinking-version-20260811.png` 并在报告内联。

### 失败与恢复

- 缺少本地配置、API Key、测试正文或保护词时，API-002 记为“阻塞”并非零退出，不改用 Mock。
- HTTP、JSON、保护词或 reasoning 约束任一失败时，API-002 失败并保留脱敏证据；生产链路仍按既有逻辑回退本次原声。
- `.env.integration.local` 在执行后保留供本机复验但必须被 `.gitignore` 排除；报告只记录变量名与配置状态，不记录值。

本节由用户“保留千问这一套，然后关闭 reasoning”的明确指令批准。

## 18. 2026-08-11 千问 Flash 切换回归

### 外部依赖矩阵

| 外部边界 | 用例与用途 | 环境、端点、账号与权限 | 变量与敏感性 | 副作用、清理与确认状态 |
| --- | --- | --- | --- | --- |
| 阿里云百炼 `qwen-flash` | API-003；验证实际模型切换、非思考结构化改写和同输入耗时 | 当前北京地域 HTTPS `compatible-mode/v1`；现有 API Key 已配置；同一固定测试正文与保护词 | API Key 只从权限 `0600` 的模型配置读取；`.env.integration.local` 不跟踪；输出不含正文 | 一次短文本只读推理，只产生极少 token 费用，无远端写入和清理对象；用户已明确要求切换 |
| macOS Bundle、ZIP、签名与 LaunchServices | UI-053；正式包模型、版本与安装一致性 | 有效 `VoiceInput Local Code Signing`；`mac-app/dist` 与 `/Applications` 可写 | 无新增秘密 | 保留 `0.1.9 (10)` App、ZIP 和脱敏截图；不修改 TCC |

### 自动化与真实边界

- `UT-039` 检查 `ModelConfiguration.default.rewrite == .qwenFlash` 与 `LocalModelConfiguration.default.rewrite.model == .qwenFlash`；实现前两项应因仍为 `.qwenPlus` 失败。入口：`swift run --package-path mac-app -c release VoiceInputCoreTests`。
- `API-003` 执行 `swift run --package-path mac-app -c release VoiceInputRewriteIntegrationTests -- --config <model-config.json> --env .env.integration.local --expected-model qwen-flash`。测试入口在联网前要求本机配置精确为 `qwen-flash`；然后复用生产请求构造和解析，期望 HTTP 2xx、请求模型精确、`enable_thinking=false`、四字段类型正确、保护词全保留、`reasoning_content` 为空且 `reasoning_tokens` 缺失或为 `0`。记录同输入 Plus 基线和 Flash 当次耗时，但不把相对加速比例作为稳定 SLA。
- `UI-053` 完成核心测试、真实 API-003、Release 构建、稳定签名、发布脚本、ZIP 完整性、版本和二进制 SHA-256 门禁；用正式安装包设置页确认 Picker 为“千问 Flash”、系统版本为 `0.1.9 (10)`。模型与版本截图分别保存为 `mac-app/qa/native-qwen-flash-model-20260811.png`、`mac-app/qa/native-qwen-flash-version-20260811.png` 并在报告相邻内联；AX 树必须在同一正式实例读取两个检查点。

### 失败与恢复

- 当前配置、预期模型、HTTP、JSON、reasoning 或保护词任一不满足时 API-003 必须非零退出，不能用 Plus 或 Mock 冒充 Flash 通过。
- Flash 真实调用失败时，正式链路仍回退本次原声；用户可在设置页选择“千问 Plus”并保存，不需要迁移配置格式。
- 测试报告记录配置字段名、模型 ID、HTTP 状态、耗时、约束和清理状态，不记录 API Key、原始正文或改写正文。

本节由用户本轮明确切换要求批准。

## 19. 2026-08-14 改写完成后 Web/Electron 输入框写入回归

### 外部依赖矩阵

| 外部边界 | 用例与用途 | 环境、数据与权限 | 变量与敏感性 | 副作用、清理与确认状态 |
| --- | --- | --- | --- | --- |
| macOS Accessibility / CGEvent / TCC | UI-060；验证定向键盘写入不再依赖 Web/Electron 的 AX 假成功 | 当前已登录图形会话；`/Applications/VoiceInput.app` 已有辅助功能权限 | 无环境变量；不读取用户正文或 TCC 数据库 | 不接受、撤销或重置权限；保留用户原状态 |
| Chrome 本地 Web 输入框 | UI-060；覆盖与实际 Codex 编辑器同类的 Web 文本控件 | `http://127.0.0.1:5173/qa/input-insertion-regression.html`；固定非敏感文本 | 不使用账号、密钥、用户正文或外网 | 不提交表单；验收后关闭测试页并停止本地服务 |
| 阿里云百炼 `qwen-flash` | API-008；确认输出端修复未破坏改写请求与结构化响应 | 现有北京地域 HTTPS 配置、有效 API Key 和模型权限 | Key 只从本机 `0600` 配置读取；测试正文只从已忽略 `.env.integration.local` 读取；输出不含正文 | 一次短文本只读推理，只产生极少 token 费用；无远端持久化副作用 |
| Bundle、稳定签名、ZIP 与本地安装 | UI-061；强制新版本交付 | `mac-app/dist`、`/Applications`、`VoiceInput Local Code Signing` | 只记录公开版本、签名元数据和哈希 | 保留新 App 与版本化 ZIP；不删除用户数据 |

### 自动化与真实边界

- `UT-053` 检查 `CrossApplicationTextInsertionPlan.default.attempts` 的顺序精确为 `.clipboardPaste → .unicodeTyping → .accessibilitySelectedText`，并断言只有实际前台 PID 与捕获目标 PID 一致时允许全局键盘事件；防止回归到直接相信激活请求、Unicode 发送或 `kAXSelectedTextAttribute` 的不可验证成功。入口：`swift run --package-path mac-app -c release VoiceInputCoreTests`。
- `API-008` 执行 `swift run --package-path mac-app -c release VoiceInputRewriteIntegrationTests -- --config <model-config.json> --env .env.integration.local --expected-model qwen-flash --formatting-cases`；期望 HTTP 2xx、四字段结构正确、保护词、列表总领句与顺序保持，且不输出 Key 或正文。
- `UI-060` 先在实际 macOS 图形会话打开本地 Web 验收页并聚焦空 `textarea`，再以正式安装包的隔离 QA 参数运行 `--qa-simulated-input '改写完成自动写入验收' --qa-target-bundle-id com.google.Chrome`。期望系统实际前台 PID 等于 Chrome 主进程，Web 输入框内容精确出现一次，`input` 事件计数为 `1`，日志为 `insertion_outcome=pasted`；截图保存为 `mac-app/qa/native-web-input-insertion-0.1.17-20260814.png` 并在 `test-report.md` 内联渲染。
- `UI-061` 完成核心测试、Release 构建、`verify-release-app.sh`、ZIP `unzip -t`、dist/安装主程序 SHA-256 一致性和真实设置页版本验收；设置页、`Info.plist`、脚本期望和 ZIP 文件名必须一致。

### 失败、隐私与清理

- 不读取输入框周边正文；UI-060 只在专用空白 QA 页中读回固定验收文本与事件计数。
- UI-060 在目标激活未被系统确认时必须返回 `copied_to_clipboard`，不得向当前前台应用发送 `Command+V` 或 Unicode 事件。
- 若正式安装包的 TCC 权限失效、本地页不可达、Computer Use 不可用或无法保存无敏感截图，UI-060 记为“阻塞”，不以 TextEdit、Mock 或代码检查替代。
- API-008 缺失配置、凭证、测试正文或保护词时记为“阻塞”；HTTP、JSON 或语义约束失败时记为“失败”，不使用 Mock 替代。
- UI-060 验收后关闭专用测试页，停止本地 Vite 服务，删除 QA 偏好域并正常恢复正式 VoiceInput 实例；不保存测试页表单数据。

本节由用户 2026-08-13 “排查并修复”指令批准。
