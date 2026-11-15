<p align="center">
  <img src="assets/voice-input-icon.svg" width="104" height="104" alt="声流图标">
</p>

<h1 align="center">声流 VoiceInput</h1>

<p align="center">
  面向 macOS 的原生语音输入工具。把自然口述实时识别、保守整理，并写回当前文本框。
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111111?logo=apple&logoColor=white">
  <img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-F05138?logo=swift&logoColor=white">
  <img alt="Version 0.1.17" src="https://img.shields.io/badge/version-0.1.17-blue">
  <img alt="Beta" src="https://img.shields.io/badge/status-beta-orange">
</p>

<p align="center">
  <img src="mac-app/qa/primary-navigation-home-modes-0.1.16-20260813.png" width="920" alt="声流主页：录音检测、输出模式和最近一次输入">
</p>

## 为什么是声流

多数语音输入只负责“听写”。声流把输入过程拆成清晰的两阶段：实时 ASR 先得到原声转写，再按用户选择输出原声或进行轻量改写。轻量改写只清理口头词、重复和明显语病，优先保留数字、时间、否定、专有名词和不确定语气。

- **全局唤起**：默认使用单独 `Fn`，按一次开始、再按一次结束；也可录制普通组合键。
- **实时反馈**：录音时显示音量波形和实时识别结果，处理状态集中在紧凑浮层中。
- **两种输出**：随时切换“轻量改写”和“原声转写”，改写失败时降级使用本次原声。
- **跨应用写入**：完成后优先写入当前可编辑文本框；目标不可用时保留结果并给出明确提示。
- **独立模型配置**：ASR 与改写阶段分别保存、验证和移除配置，互不覆盖。
- **可控本地历史**：完整历史默认关闭；开启后才把成功结果持久化到本机。
- **系统级体验**：原生 SwiftUI、菜单栏入口、开机启动、麦克风与辅助功能状态检查。

## 一次输入如何完成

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

    alt 存在安全的可编辑目标
        App->>Target: 写入最终文本
    else 目标不可用
        App->>App: 保留结果并提示未找到文本框
    end
```

## 当前模型支持

默认配置面向阿里云百炼：

| 阶段 | 默认模型 | 默认端点 | 作用 |
| --- | --- | --- | --- |
| 实时 ASR | `qwen3-asr-flash-realtime` | `wss://dashscope.aliyuncs.com/api-ws/v1/realtime` | 音频 → 原声转写 |
| 轻量改写 | `qwen-flash` | `https://dashscope.aliyuncs.com/compatible-mode/v1` | 原声转写 → 保守整理 |

两个阶段各自拥有 `Base URL`、`API Key`、保存状态与真实连接验证。当前正式输入只开放 `qwen3-asr-flash-realtime`；改写阶段还保留 `qwen-plus` 作为可选模型。

## 环境要求

- macOS 14 或更高版本
- Swift 6 工具链
- 可用的代码签名身份；正式日常使用建议采用稳定签名
- 麦克风权限
- 使用全局 `Fn` 与跨应用写入时需要辅助功能权限
- 可访问所配置云端模型的网络与 API Key

> 当前版本依赖云端 ASR 与云端改写，不是离线语音识别工具。模型费用、内容处理与保留策略以实际服务商条款和账户配置为准。

## 本地构建

```bash
git clone git@github.com:Panghu98/VoiceInput.git
cd VoiceInput
./mac-app/scripts/build-app.sh
open mac-app/dist/VoiceInput.app
```

构建脚本默认查找名为 `VoiceInput Local Code Signing` 的稳定签名身份。没有该身份时，可以仅为隔离开发验证显式使用 ad-hoc 签名：

```bash
VOICEINPUT_SIGNING_IDENTITY=- ./mac-app/scripts/build-app.sh
```

ad-hoc 签名不适合作为日常安装包：重新构建后 macOS 可能要求重新授予辅助功能权限。需要稳定使用时，请配置持久代码签名身份，并将构建出的 `VoiceInput.app` 放入“应用程序”目录。

## 首次使用

1. 打开“模型”，分别填写并保存 ASR 与改写阶段的 API Key。
2. 对两个阶段分别执行“验证连接”，确认真实端点和模型权限可用。
3. 打开“系统”，授予麦克风和辅助功能权限。
4. 将光标放到普通文本框，按一次 `Fn` 开始录音，再按一次结束。
5. 录音期间按 `Esc` 可以取消本次输入，不会产生历史记录。

如果 `Fn` 同时触发输入源、表情或系统听写，请先在 macOS“键盘”设置中关闭对应动作，或在声流中改用普通组合键。

## 数据与隐私

| 数据 | 默认行为 | 本地位置 |
| --- | --- | --- |
| 模型配置与 API Key | 保存在本机，目录权限 `0700`、文件权限 `0600` | `~/Library/Application Support/VoiceInput/model-config.json` |
| 完整输入历史 | 新安装默认保留 7 天，可选 1/7/30 天或关闭；保留已有用户的关闭选择 | `~/Library/Application Support/VoiceInput/input-history.json` |
| 每日字符统计 | 只保存日期与聚合字符数，不保存正文 | `~/Library/Application Support/VoiceInput/daily-character-statistics.json` |
| 诊断日志 | 记录阶段、事件、耗时和脱敏错误，不记录 API Key、音频或输入正文 | `~/Library/Logs/VoiceInput/voice-input.log` |

API Key 当前保存在权限收紧的本地 JSON 文件中，而不是 macOS Keychain。不要把该文件、真实 `.env`、录音或诊断日志提交到仓库。密码字段或系统安全输入区域会在采集音频前阻止录音。

## 开发与验证

```bash
# 后台回归，逐项保存结果和耗时；先安装 prototype 的锁定依赖
npm --prefix prototype ci
python3 scripts/run-regression.py --output mac-app/.build/regression

# 可选真实云端检查：使用已确认的本机模型配置；不输出密钥或正文
# --live-config <model-config.json>：当前 ASR / LLM 客户端各一次
# 同时添加 --live-env <.env.integration.local>：追加现有豆包流式与改写专项
# 真实原生窗口、物理按键、采音和跨应用输入仍需独立验收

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

声流目前处于 **Beta / 主动开发** 阶段，适合本地试用与持续验证，尚未提供 App Store、Developer ID 公证安装包或公开 Release 下载。仓库当前也未声明开源许可证；未经许可，请勿将代码或构建产物用于再分发。
