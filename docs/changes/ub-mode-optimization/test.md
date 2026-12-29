# 验证计划

日期：2026-11-15。测试数据均为固定合成数据。已有生产文件只读，用量与历史测试使用随机临时目录。

| 依赖 | 用途、环境与端点 | 账号、权限、变量与敏感性 | 清理方式 | 用例 |
| --- | --- | --- | --- | --- |
| macOS 文件系统 / Foundation | 本机临时文件真实读写、原子替换、并发保存和权限 | 随机临时目录；无账号、无环境变量；合成内容 | defer / trap 删除临时目录 | CORE、STORE |
| AVFoundation / CoreAudio | PCM 转换、环形缓冲、生命周期；只读设备枚举 | 既有权限；不采集麦克风，不修改设备；设备名称不入报告 | 测试进程退出、临时文件删除 | AUDIO、MIC |
| AppKit / UserDefaults | 隐藏窗口尺寸与麦克风设置生命周期、独立剪贴板 | 不可见 NSWindow；随机 suite、独立 NSPasteboard；不激活窗口或写用户剪贴板 | 移除 suite 与命名 pasteboard | SETTINGS、WINDOW |
| URLSession 可控响应 | 验证生产客户端响应解析、计量和错误处理 | fixture.invalid，合成密钥；此项不是云端集成 | 临时文件删除 | CLIENT |
| 豆包 ASR / Seed 2.0 Mini | 当前配置 openspeech.bytedance.com / ark.cn-beijing.volces.com；现有正式端点与模型 | 只读 ~/Library/Application Support/VoiceInput/model-config.json；现有 API Key 敏感，不输出；固定合成语音和文本各一次；沿用既有配置及脚本约定 | 音频、隔离日志和用量删除；生产数据摘要前后比较 | LIVE |
| Node / Vite | 本地 Web 原型构建、状态机与静态路由 | 固定本地 fixture，无账号；npm registry 安装锁定依赖 | 构建产物忽略，保留发布结构 | WEB |
| 本机签名、ZIP、/Applications | 稳定 VoiceInput Local Code Signing；0.1.81 (81) 发布 | 既有签名与安装权限，无新变量；旧应用保留恢复副本 | 保留 ZIP、旧包与被自动检查阻止清理的空暂存目录 | RELEASE |
| Computer Use / 正式安装窗口 | 页面导航、版本、录音、取消、输入、设置、历史与统计 | 仅可确认后台的读取与截图；点击、键盘、重启无法保证后台时不执行；真实录音数据与实体 Fn 配合未确认 | 不保存历史正文截图，不改变前台 | UI、HARDWARE |

## 用例与验收

- CORE：所有现有核心检查；记录优化前后结果。新增并发读改写、文件格式、失败保留旧数据和权限用例。
- AUDIO：C 环形缓冲 ASan / UBSan / TSan，PCM、蓝牙格式、capture state、音频投递、生命周期。合成音频只存临时目录。
- CLIENT / LIVE：可控错误分支与当前实际 ASR / LLM 各一次。固定语音“今天下午三点开会”；只报告匹配布尔值、用量和耗时。脚本检查模型与端点，改变则停止，不猜测配置。
- SETTINGS / WINDOW：麦克风路由纯逻辑、隐藏窗口设置生命周期、窗口迁移、独立剪贴板；不把这些测试称为完整 UI 验收。
- WEB：状态机、路由、生产构建。配套 crapper / dryer / mutator 检查支持的源码；Swift 不受支持的指标明确标为不适用。
- RELEASE：核心 Release 测试、Release app 构建、签名策略、verify-release-app.sh、ZIP 完整性、解包、安装与 SHA-256 一致。
- UI / HARDWARE：实际安装系统版本、真实麦克风、Fn、跨应用输入、保存重开、完整导航。仅在不抢焦点的前提下执行。无法执行就阻塞，不能用静态或离屏证据替代。

不向未确认的新端点发送任何数据。不改变生产配置、历史、统计或用户偏好。

## 专项集成补充清单

在已有测试入口核对后，补充运行仓库中独立的 ASR 流式、普通改写、三类排版、自定义提示词和配置导入导出探针。仍只使用当前豆包 ASR / Seed 2.0 Mini 端点与现有密钥，不切换供应商。每个场景执行一次；ASR 按既有脚本的两个分包大小执行。请求使用既有固定测试数据，不采集麦克风，也不播放音频。

| 依赖与用例 | 配置、敏感性与权限 | 数据与预期 | 清理 |
| --- | --- | --- | --- |
| LIVE-ASR：VoiceInputDoubaoASRIntegrationTests | 当前 model-config.json 的 asr 字段；脚本强制核对现有正式端点；Key 不输出 | 既有系统合成固定句；逐块发送、字节守恒、唯一空终包、结果匹配 | 临时音频删除，WebSocket 关闭 |
| LIVE-REWRITE、LIVE-FORMAT | 只读原工作区 /Users/panghu/work/voice-input/.env.integration.local；已忽略，10 个现有变量非空；文档确认其为固定非敏感测试数据 | VOICEINPUT_INTEGRATION_TEXT / PROTECTED_TOKENS；VOICEINPUT_FORMAT_ORDERED_*、UNORDERED_*、SINGLE_*；输出四字段、关闭思考、保留保护词及顺序 | 不复制或修改环境文件；日志只保留数量与布尔值 |
| LIVE-PROMPT、LIVE-TRANSFER | 当前 rewrite 配置；使用脚本自带固定短句和提示词 | 句末规则生效；导出、导入、重开一致；目录0700、文件0600；导入后真实请求通过 | 凭据副本置于随机私有目录，请求前删除；生产文件摘要前后比较 |

中英混合与轻量改写场景需要的 VOICEINPUT_MIXED_LANGUAGE_*、VOICEINPUT_LIGHTWEIGHT_* 不在当前已核对环境文件中，相关专项矩阵不执行。其它供应商与持续性能测试未配置或未纳入本轮固定请求范围。报告单独列为未覆盖，不用上述成功请求代替。
