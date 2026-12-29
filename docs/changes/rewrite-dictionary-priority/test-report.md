# 词典优先改写测试报告

2026-11-18，北京时间。0.1.83（内部构建 83）已安装并后台启动。已保存的用户提示词与本版本默认值逐字一致。正式文本在十个模型用例中通过九个，旧版通过七个。TERM-08 仍有误判。关于页真实 UI 单独验收。

## 环境与输入

macOS 27.0.1（26A434），Apple Silicon，Swift 6.3.3。测试账号为当前配置的北京火山方舟，模型为 doubao-seed-2-0-mini-260428。配置只从本机读取。使用温度 0、关闭思考、开启语法校验，用相同测试词典和自拟文字分别运行两版生产请求构造器及响应解析器。词典数据按用例单独指定。端点、权限、变量与输入见 [测试设计](test.md)，可复现实例见 [用例脚本](evidence/compare.py)。测试不读取个人输入历史，无远端持久对象。

## 最终模型对照

下表仅记录实际命中或误选的术语。通过还要求保护词按顺序保留、错误形式消失、HTTP 2xx、四字段类型正确及生产解析成功。对 TERM-07、08、10 同时核查未错误引入英文。两版全部返回 HTTP 2xx 和有效结构。

| 用例 | 片段及语境 | 预期 | 旧版实际 | 安装版实际 | 请求耗时（旧 / 新，毫秒） |
|---|---|---|---|---|---|
| TERM-01 | type less / 语音输入 | Typeless | ✓ Typeless | ✓ Typeless | 1012 / 786 |
| TERM-02 | super 威斯珀 / 听写 | Superwhisper | ✓ Superwhisper | ✓ Superwhisper | 1080 / 774 |
| TERM-03 | 道克尔 / 运行容器 | Docker | ✓ Docker | ✓ Docker | 852 / 723 |
| TERM-04 | 瑞迪斯 / 缓存过期 | Redis | ✗ 保留「瑞迪斯」 | ✓ Redis | 711 / 783 |
| TERM-05 | Git 哈布 / 推送分支 | GitHub | ✓ GitHub | ✓ GitHub | 679 / 651 |
| TERM-06 | Type 斯克里普特 / 类型检查 | TypeScript | ✓ TypeScript | ✓ TypeScript | 1685 / 760 |
| TERM-07 | 编辑器里的光标 / 行尾 | 光标 | ✓ 光标 | ✓ 光标 | 1006 / 1406 |
| TERM-08 | 道克尔 / 今天到了 | 道克尔 | ✗ 误替换为 Docker | ✗ 误替换为 Docker | 790 / 743 |
| TERM-09 | git 哈布 / 自定义连字符 | Git-Hub | ✗ 使用 GitHub，遗漏连字符 | ✓ Git-Hub | 832 / 744 |
| TERM-10 | 苹果 / 明天到货 | 苹果 | ✓ 苹果 | ✓ 苹果 | 1434 / 609 |

安装版十组实测共用 8.17 秒，退出状态 1。此状态来自 TERM-08 的术语断言。旧版列取自相同模型、数据和测试程序的第三轮，未重复发送相同对照。 [逐例状态与耗时](evidence/comparison.json)

## 追加词典说明的试验

| 轮次 | 改动 | 旧版 / 候选版 | 观察 |
|---|---|---|---|
| 首轮，8 组 | 候选词结合上下文确认 | 6 / 6 | 修复 Redis，但将光标改成 Cursor，无语境的近音也被替换。 |
| 第二轮，10 组 | 明确用途线索和不翻译规则，并增加两个新样例 | 7 / 8 | 尊重 Git-Hub 的自定义拼法，两个歧义样例仍失败。 |
| 第三轮，10 组 | 加入 Terminal 与 Swift 两个简短反例；这两个词均未出现在计分样例中 | 7 / 9 | 光标得以保留；模糊的人名仍不可靠。 |
| 替代说明，10 组 | 改为先判断场景、仅保留终端示例 | 7 / 8 | Redis 再次漏改，人名仍误判。 |
| 最终安装构建，10 组 | 选用第三轮说明，重新构建并复测 | 7 / 9 | 与第三轮逐例结果一致。 |

各轮耗时依次为 15.92、20.53、19.05、11.77、8.17 秒。每轮至少一个反例未过，比较脚本退出 1；所有候选均沿用用户确认的可编辑提示词。[首轮](evidence/first-comparison.json) · [第二轮](evidence/second-comparison.json) · [第三轮](evidence/third-comparison.json) · [替代说明](evidence/alternative-comparison.json)

## 配置与发布验收

| 用例 | 输入与预期 | 实际结果 |
|---|---|---|
| CORE | 默认、重置、自定义、原声及现有核心测试 | 594 通过，0 失败，退出 0，1.1 秒 |
| CFG | 当前配置只更新 rewrite.systemPrompt，其他 JSON 字段逐项相等；正式请求应携带当前词典 | 原子更新后核对相等，文件权限 0600。使用生产设置加载及构造器验证默认词、追加词、词典和正文；没有将个人词典写入证据。退出 0。 |
| REL | Release、新签名、安装、ZIP 与版本一致 | Release 5.12 秒，退出 0；发布验证对 dist、ZIP 解包和 /Applications 均通过；ZIP 完整，三份主程序 SHA-256 相同。 |
| RUN | 旧进程退出、后台启动新版 | 原 PID 已退出，安装路径的新 PID 与本次启动日志对应；运行版本 0.1.83，内部构建 83。 |
| UI | 真实安装应用“设置 → 关于”显示单行 0.1.83 | 待验收。后台读取和启动可用，原生点击与键盘导航缺少不抢焦点保证。程序包及运行日志不替代窗口验收。 |

SHA-256 为 ee6f2d7b8923d90a89d442cbe62f90fdf7a5cecbbf89f7598a4134f97cd29fb3。清理了 107 个旧应用副本、91 个旧 ZIP、1 个旧 DMG，以及相应安装暂存目录。正式安装和 dist 保留 0.1.83。配置和个人数据目录不在清理范围内。 [发布核对](evidence/release.json)

## 复核命令

在本工作区运行以下命令。baseline 探针用本工作区的集成测试入口链接已发布 0.1.82 的 VoiceInputCore，使用完全相同的测试参数；目标应用使用当前版本的生产构造器。探针只输出状态、词条匹配数量与耗时。

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
zsh mac-app/scripts/build-app.sh
swift build --package-path mac-app -c release --product VoiceInputRewriteIntegrationTests
old_bins=/Users/panghu/work/voice-input-version-label/mac-app/.build/release
mkdir -p mac-app/.build/terms-compare
swiftc -O -I "$old_bins/Modules" mac-app/Tests/VoiceInputRewriteIntegrationTests/main.swift "$old_bins"/VoiceInputCore.build/*.swift.o -o mac-app/.build/terms-compare/baseline
python3 docs/changes/rewrite-dictionary-priority/evidence/compare.py mac-app/.build/terms-compare/baseline mac-app/.build/release/VoiceInputRewriteIntegrationTests "$HOME/Library/Application Support/VoiceInput/model-config.json" /tmp/voiceinput-terminology-results.json
zsh mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app
zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app
unzip -tq mac-app/dist/VoiceInput-0.1.83-83-macOS.zip
shasum -a 256 mac-app/dist/VoiceInput.app/Contents/MacOS/VoiceInput /Applications/VoiceInput.app/Contents/MacOS/VoiceInput
```

本轮输入为模拟识别错误的文字，未测试麦克风和语音识别模型。对短句中可能的人名仍需单独验证。模型用例存在失败，本次保留本地分支，未发起 PR。
