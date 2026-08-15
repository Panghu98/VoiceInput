---
change_id: doubao-seed-2-mini-rewrite
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
status: 编码验证通过，真实集成阻塞
updated_at: 2026-08-15
---

# 豆包 Seed 2.0 Mini 测试报告

## 1. 结论

- 核心回归与请求契约：通过，`202 通过，0 失败`。
- 全量 Release 编译：通过；`VoiceInput`、`VoiceInputCoreTests`、`VoiceInputRewriteIntegrationTests` 均成功生成。
- 真实火山方舟 API 与 30 次性能基准：阻塞，未发起网络请求。
- Computer Use、版本递增、App 打包、安装和发布一致性：按用户要求本轮不执行。

因此，本报告只确认“编码与非 UI 自动化验证完成”，不确认真实 RT 已达到约 1 秒，也不确认发布包完成。

## 2. 运行环境

| 项目 | 状态 |
| --- | --- |
| 日期与时区 | 2026-08-15，Asia/Shanghai |
| Worktree | `/Users/panghu/.codex/worktrees/voice-input-doubao-rewrite` |
| 分支 / 基线 | `codex/feat-doubao-seed-2-mini-rewrite` / `f9c689c` |
| 构建模式 | Swift Package Release |
| 敏感信息 | 未输出 API Key、固定测试正文或模型响应正文 |

## 3. 外部依赖与配置状态

| 依赖 | 端点 / 模型 | 配置状态 | 结果 | 清理 |
| --- | --- | --- | --- | --- |
| 火山方舟 | `https://ark.cn-beijing.volces.com/api/v3` / `doubao-seed-2-0-mini-260428` | 未发现可用豆包本地配置；当前本机保存模型为 `qwen-flash`；配置文件权限 `0600` | API-008、PERF-001 阻塞；未联网 | 无远端调用或副作用 |
| 固定测试夹具 | `.env.integration.local` | 新 Worktree 中不存在；未读取其他 Worktree 的忽略文件 | API-008、PERF-001 阻塞 | 无文件生成 |

执行真实测试前需确认：已开通目标模型的火山方舟 API Key、本地临时 `0600` 配置文件、忽略的固定正文和保护词。只确认变量名与脱敏状态，不在报告记录值。

## 4. 用例结果

| 用例 | 需求 | 输入 | 预期 | 实际 | 耗时 | 退出状态 |
| --- | --- | --- | --- | --- | --- | --- |
| 基线 | 回归 | 变更前完整核心测试 | 全部通过 | `189 通过，0 失败` | 本轮开始时执行 | `0` |
| TEST-001 红灯 | REQ-001 至 REQ-003 | 新豆包模型、协议和切换测试 | 实现前失败且原因匹配 | 缺少模型 case、切换策略和强类型请求标签 | `1.4s` | `1` |
| UT-053 | REQ-001 | 模型元数据与全新默认配置 | 模型、提供方、固定 ID、地址一致 | 通过 | 包含在核心回归 | `0` |
| UT-054 | REQ-002 | 千问与豆包正式请求 | 只发送各自关闭思考字段，保持 JSON 非流式单请求 | 通过 | 包含在核心回归 | `0` |
| UT-055 | REQ-002 | 千问与豆包连接验证 | 地址、模型和提供方字段正确 | 通过 | 包含在核心回归 | `0` |
| UT-056 | REQ-003 | 跨提供方、同提供方与切回保存模型 | 跨提供方清密钥；同提供方复用；切回恢复 | 通过 | 包含在核心回归 | `0` |
| 完整核心回归 | 全部 | `VoiceInputCoreTests` | 无回归 | `202 通过，0 失败` | 构建缓存命中 | `0` |
| BUILD-001 | REQ-001 至 REQ-003 | 全量 Swift Package Release 编译 | 所有产品编译 | 通过 | 首次 `28.92s`；最终增量 `3.74s` | `0` |
| API-008 | REQ-002 | 真实豆包短中文改写 | HTTP 2xx、四字段、无思考、语义保护 | 阻塞：缺少已确认豆包配置与夹具 | 未执行 | 未启动 |
| PERF-001 | REQ-003 | 同一短文本顺序请求 30 次 | `p50 <= 800ms`、`p95 <= 1200ms` | 测试入口已实现；真实统计阻塞 | 未执行 | 未启动 |

## 5. 命令与约束检查

执行的主要命令：

```text
swift run --package-path mac-app -c release VoiceInputCoreTests
swift build --package-path mac-app -c release
```

待配置后执行的真实性能命令形态：

```text
swift run --package-path mac-app -c release VoiceInputRewriteIntegrationTests -- --config <豆包临时配置> --env .env.integration.local --expected-model doubao-seed-2-0-mini-260428 --iterations 30
```

约束检查：

- 豆包请求含 `thinking.type=disabled` 且不含 `enable_thinking`。
- 千问请求含 `enable_thinking=false` 且不含 `thinking`。
- 两者都保持 `response_format.type=json_object`、`temperature=0`、`stream=false`。
- 未增加重试、第二次模型调用、正文日志或密钥日志。
- 未把 Mock、编译或单元测试描述为真实火山方舟通过。

## 6. 异常、清理与未覆盖项

- 预期失败阶段出现 Swift 编译错误，原因与待实现接口完全一致；实现后已消除。
- 外部集成预检只读取模型 ID、密钥是否配置的布尔值与文件权限；没有读取或输出密钥。
- 未产生远端数据、临时密钥文件、截图、App、ZIP 或 `/Applications` 变更，无需清理。
- 未覆盖：真实模型正确性、30 次 RT 分位数、真实设置页交互、运行 Bundle 版本、ZIP 与安装包哈希一致性。

## 7. 下一步

1. 用户确认真实豆包测试配置后，执行 API-008 与 PERF-001，并把新鲜结果补入本报告。
2. 用户确认打包后，递增版本与构建号，构建 Release App、生成版本化 ZIP、安装同一构建并执行发布一致性门禁。
3. 按用户当前要求不执行 Computer Use；如后续需要真实 UI 证据，再单独确认。
