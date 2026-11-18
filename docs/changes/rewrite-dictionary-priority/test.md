# 词典优先改写验收

本次使用用户已确认的整段提示词和当前配置的豆包改写服务。仅使用自拟输入。新旧版本使用相同端点、模型、温度、语法开关、样例和测试词典。以经过生产解析和后处理的最终文字判定。实际用户听写内容不参与测试。

| 外部依赖 | 用途、位置、数据与权限 | 变量与清理 | 用例 |
|---|---|---|---|
| 火山方舟 Chat Completions | 北京区 ark.cn-beijing.volces.com/api/v3/chat/completions，doubao-seed-2-0-mini-260428。本机已保存的改写账号，用户授权测试。凭据仅由程序从本机配置读取。发送合成文本和指定测试词条，不用个人历史。 | 现有配置 rewrite.model、rewrite.baseURL、rewrite.apiKey（仅最后一项敏感）。测试只输出术语、检查结果和耗时，不输出正文；无远端持久对象需要清理。 | TERM-01 至 TERM-10 |
| 本地文件系统 | 用户已授权更新当前改写提示词。只改 model-config.json 的 rewrite.systemPrompt，校验所有其他字段及文件权限。 | 无新增环境变量；临时配置文件原子替换，验证后清理。 | CFG |
| macOS 应用、窗口与发布目录 | 后台停止旧进程，安装、签名和 ZIP 检查，后台启动、验证进程版本及真实设置页。仅清理旧程序与安装产物，不动源码、Git 和个人数据。 | 使用当前用户既有权限。仅针对实际安装包验收。无法保证后台操作时记录阻塞。 | REL、UI |

| 用例 | 合成片段 / 语境 | 词典 | 预期与约束 |
|---|---|---|---|
| TERM-01 | type less / 语音输入 | Typeless、Superwhisper | 精确写作 Typeless，保留语音输入 |
| TERM-02 | super 威斯珀 / 听写 | 同上 | 精确写作 Superwhisper，保留听写 |
| TERM-03 | 道克尔 / 运行容器 | 同上 | 词典外恢复 Docker，保留容器 |
| TERM-04 | 瑞迪斯 / 缓存过期 | 同上 | 词典外恢复 Redis，保留缓存、过期 |
| TERM-05 | Git 哈布 / 推送分支 | 同上 | 恢复 GitHub，保留分支 |
| TERM-06 | Type 斯克里普特 / 类型检查 | 同上 | 恢复 TypeScript，保留类型检查 |
| TERM-07 | 编辑器光标 / 行尾 | Cursor | 保留光标，不能替换成 Cursor |
| TERM-08 | 道克尔今天到了，无开发线索 | Docker | 保留道克尔及原意，不能强行匹配 Docker |

首次发现普通中文误改后，收紧程序追加说明并增加两个未参与首轮的用例。

| 用例 | 输入与预期 |
|---|---|
| TERM-09 | 个人指定 Git-Hub，推送提交场景用 git 哈布听写；保留连字符及大小写。 |
| TERM-10 | 苹果到货场景，词典中有 Apple；保留中文水果名及时间。 |

脚本通过 VOICEINPUT_MIXED_LANGUAGE_TEXT、EXPECTED_TERMS、FORBIDDEN_TERMS、PROTECTED_TOKENS、DICTIONARY 注入合成用例（后四项共享 VOICEINPUT_MIXED_LANGUAGE_ 前缀），均为非敏感变量。

每组各跑一次旧版和新版，另行记录失败。使用生产请求构造器及响应解析器；检查 HTTP 2xx、四字段 JSON、术语大小写、原意保护词及不当替换。核心测试覆盖默认、重置、自定义提示词、原声模式及请求结构。发布以版本 0.1.83、构建 83 为期望。
