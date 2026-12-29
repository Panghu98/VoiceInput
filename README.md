<p align="center">
  <img src="assets/voice-input-icon.svg" width="104" height="104" alt="声流图标">
</p>

<h1 align="center">声流 VoiceInput</h1>

<p align="center">
  macOS 原生语音输入工具。用快捷键开始录音，将口述转成原声或轻量改写后的文字，再写入当前文本框。
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111111?logo=apple&logoColor=white">
  <img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-F05138?logo=swift&logoColor=white">
  <img alt="Beta" src="https://img.shields.io/badge/status-beta-orange">
</p>

<p align="center">
  <img src="assets/voice-input-workbench.png" width="810" alt="声流主页，左侧为主页、统计、词典和历史，右侧显示今日输入、快捷键、输出模式及最近一次输入">
  <br>
  <sub>0.1.84 原生主页，使用示例数据离屏渲染。</sub>
</p>

## 安装与首次使用

安装包适用于运行 macOS 14 或更新版本的 Apple Silicon Mac。首次安装或从 0.1.87 及更早版本升级时，打开 DMG，将 `VoiceInput.app` 拖入“应用程序”。[GitHub 最新发布](https://github.com/Panghu98/VoiceInput/releases/latest)

1. 首次打开时，按欢迎页提示授予麦克风权限。自动写入和默认 `Fn` 快捷键需要辅助功能权限，授权后按提示重启。
2. 从欢迎页打开模型设置，填写语音识别的模型、Base URL 和 API Key。点击“验证连接”，成功后点击“保存”。使用“轻量改写”时，再配置并保存改写模型。只用“原声”时，配置语音识别即可。
3. 返回欢迎页，点击“开始使用声流”。如果暂不授予辅助功能权限，选择“先使用手动粘贴”，并在“录音与输入”设置组合键。
4. 在“主页”选择输出模式。将光标放在可编辑文本框里，按一次快捷键开始录音，再按一次完成。录音时可按 `Esc` 取消。

如果 `Fn` 同时触发输入源、表情或系统听写，请在 macOS“键盘”设置中关闭对应动作，或在“录音与输入”中更换快捷键。声流支持组合键和单独的 `F13`，可设为“按键切换”或“按住说话”。单独的 `Fn` 使用“按键切换”。

## 主窗口与设置

| 主窗口 | 可以做什么 |
| --- | --- |
| 主页 | 查看今日字数、平均输入速度、麦克风和快捷键。切换“原声”或“轻量改写”，从下一次输入生效。查看或复制最近一次输入的最终文字和原声。 |
| 统计 | 查看近 3 个月的输入与模型用量，按日查看 ASR 或 LLM 明细。 |
| 词典 | 搜索或添加人名、产品名和术语。轻量改写优先参考词典中的近音或同音词，并结合上下文判断。 |
| 历史 | 搜索原声和最终文字，按输出模式筛选，展开或复制记录。 |

从主窗口侧栏、菜单栏或 `⌘,` 打开设置。“模型”管理两阶段配置及导入导出，“录音与输入”管理麦克风、快捷键、提示音和波形灵敏度，“系统”管理权限、手动粘贴、主题、登录启动和本地历史。

打开“关于”时，声流会自动检查 GitHub 上的最新正式版本。也可以点应用菜单中的“检查更新…”，或点主页右下角的版本号。发现新版后，点击“更新到最新版本”，声流会在后台下载并校验更新，完成替换后自动重启。正在录音或处理语音时，等输入结束后再重试。

## 一次输入如何完成

录音浮层显示波形和实时识别结果。“原声”尽量保留说话时的用词和词序。“轻量改写”清理口头词、重复和自我修正，同时保留数字、否定和语气。

```mermaid
sequenceDiagram
    actor User as 用户
    participant App as 声流
    participant ASR as 实时 ASR
    participant Rewrite as 轻量改写
    participant Target as 当前文本框

    User->>App: 按一次 Fn 开始录音
    loop 录音期间
        App->>ASR: 发送音频块
        ASR-->>App: 返回实时转写增量
    end
    User->>App: 再按一次 Fn 结束录音
    App->>ASR: 提交并结束会话
    break 无法取得可用转写
        App-->>User: 提示识别失败或未识别到文字
    end
    ASR-->>App: 返回本次原声转写

    alt 轻量改写
        App->>Rewrite: 发送最终原声文本
        alt 改写成功
            Rewrite-->>App: 返回保守整理结果
        else 改写失败或超时
            App->>App: 降级使用本次原声
        end
    else 原声转写
        App->>App: 保留原声结果
    end

    alt 自动写入成功
        App->>Target: 写入最终文本
    else 已开启手动粘贴或无法自动写入
        App-->>User: 提示手动粘贴，或保留结果供复制
    end
```

## 当前模型支持

首次配置使用以下默认模型。

| 阶段 | 默认模型 | 默认 Base URL | 其他支持 |
| --- | --- | --- | --- |
| 语音识别（ASR） | `qwen3-asr-flash-realtime` | `wss://dashscope.aliyuncs.com/api-ws/v1/realtime` | 豆包流式语音识别 2.0 小时版，资源 ID 为 `volc.seedasr.sauc.duration`。 |
| 轻量改写（LLM） | `doubao-seed-2-0-mini-260428` | `https://ark.cn-beijing.volces.com/api/v3` | `qwen-flash`、`qwen-plus`，以及兼容 OpenAI Chat Completions 的服务。 |

两阶段可分别编辑模型、Base URL 和 API Key，并独立验证与保存。使用豆包 ASR 时，在“高级配置”中选择“豆包实时 · WebSocket”，填写资源 ID 和 `wss://openspeech.bytedance.com/api/v3/sauc/bigmodel_async`。改写卡片的“高级配置”还可调整系统提示词。

语音识别会把音频发送到已配置的识别服务。选择轻量改写时，声流会把转写文本和改写请求发送到已配置的改写服务。服务费用与数据保留策略以服务商和账户配置为准。

## 本地构建

需要 Swift 6 工具链和可用的代码签名身份。以下命令检出 0.1.88 的发布源码。

```bash
git clone --branch v0.1.88 https://github.com/Panghu98/VoiceInput.git
cd VoiceInput
./mac-app/scripts/build-app.sh
open mac-app/dist/VoiceInput.app
```

构建脚本默认查找名为 `VoiceInput Local Code Signing` 的稳定签名身份。没有该身份时，可以仅为隔离开发验证显式使用 ad-hoc 签名：

```bash
VOICEINPUT_SIGNING_IDENTITY=- ./mac-app/scripts/build-app.sh
```

ad-hoc 签名不适合作为日常安装包：重新构建后 macOS 可能要求重新授予辅助功能权限。需要稳定使用时，请配置持久代码签名身份，并将构建出的 `VoiceInput.app` 放入“应用程序”目录。

## 数据与隐私

| 数据 | 默认行为 | 本地位置 |
| --- | --- | --- |
| 模型配置与 API Key | 保存在本机，目录权限 `0700`、文件权限 `0600` | `~/Library/Application Support/VoiceInput/model-config.json` |
| 完整输入历史 | 新安装默认保留 7 天，可改为 1 天、30 天或关闭。 | `~/Library/Application Support/VoiceInput/input-history.json` |
| 字数与模型用量 | 独立保留近 3 个月的每日汇总，包括字符数、时长和 token 用量。 | `~/Library/Application Support/VoiceInput/daily-character-statistics.json`、`daily-model-usage.json` |
| 诊断日志 | 记录阶段、事件、耗时和脱敏错误，不记录 API Key、音频或输入正文 | `~/Library/Logs/VoiceInput/voice-input.log` |

导出模型配置时，请检查是否包含 API Key。请勿将个人配置、真实 `.env`、录音或诊断日志提交到仓库。声流检测到密码字段或系统安全输入时会阻止录音。

## 开发与验证

```bash
# Swift 核心回归
swift run --package-path mac-app -c release VoiceInputCoreTests

# Web 原型测试
npm --prefix prototype ci
npm --prefix prototype run test:ui

# 签名策略与 Release 包验证
./mac-app/scripts/test-signing-policy.sh
./mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app

# 提交前敏感信息门禁
./scripts/verify-repository-safety.sh
```

涉及真实模型、麦克风、辅助功能或跨应用输入的变更，必须在真实边界重新验收；单元测试和 Mock 不能替代这些检查。

原生界面的布局和验收记录见 [窗口布局验收](https://github.com/Panghu98/VoiceInput/blob/v0.1.84/docs/changes/balanced-window-proportions/test-report.md)。`prototype/` 保存 Web 交互原型。

## 目录结构

```text
VoiceInput/
├── mac-app/
│   ├── Sources/VoiceInput/       # SwiftUI App 与 macOS 系统集成
│   ├── Sources/VoiceInputCore/   # 可测试的业务规则、存储与模型协议
│   ├── Tests/                    # 核心与真实改写集成测试
│   ├── Resources/                # Info.plist 与应用图标
│   └── scripts/                  # 构建、签名与发布验证
├── prototype/                    # Web 交互原型与 UI 回归
├── docs/changes/                 # PRD、交互、技术设计与测试证据
├── scripts/                      # 仓库安全与外部协议验证
└── assets/                       # README 与品牌资源
```

## 项目状态

声流处于 Beta 阶段。GitHub Release 中的安装包使用本地稳定身份签名。未经许可，请勿再分发代码或构建产物。
