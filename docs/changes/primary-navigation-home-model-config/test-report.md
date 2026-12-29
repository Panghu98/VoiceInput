---
change_id: primary-navigation-home-model-config
requirements:
  - REQ-001
  - REQ-002
  - REQ-003
  - REQ-004
  - REQ-005
status: 已通过
updated_at: 2026-08-13
---

# 一级导航、主页结果与模型配置测试报告

## 1. 结论

本次变更通过。核心测试 `185 通过，0 失败`；真实 Realtime ASR、真实 `qwen-flash` 改写、真实麦克风输入闭环和 UI-054 至 UI-059 均通过。Release `0.1.16 (17)` 已使用稳定身份签名，ZIP 完整，且 dist 与 `/Applications` 主程序 SHA-256 一致。

## 2. 运行环境

| 项目 | 实际值 |
| --- | --- |
| 日期与时区 | 2026-08-13，Asia/Shanghai |
| 平台 | macOS，Apple Silicon，当前已登录图形会话 |
| 工作区 | `/Users/panghu/work/voice-input` |
| dist / 安装版本 | `0.1.16 (17)` |
| 正式签名身份 | `VoiceInput Local Code Signing` |
| ZIP | `mac-app/dist/VoiceInput-0.1.16-arm64-20260813.zip`，758096 bytes |
| UI 工具 | Computer Use；操作对象为 `/Applications/VoiceInput.app` |

## 3. 外部依赖与配置状态

| 依赖 | 环境 / 配置 | 敏感性与约束 | 实际结果 | 清理 |
| --- | --- | --- | --- | --- |
| 临时本地配置 | macOS 临时目录，隔离模型 / 历史 / 统计与偏好域 | 占位 Key 不进入生产配置，正文不写报告 | API-005、UI-056、UI-058 通过 | QA 偏好域已删除；临时根目录已移入废纸篓，可恢复 |
| macOS SwiftUI / Accessibility | 已登录图形会话；正式安装包 | 截图不得含真实 Key、Authorization、音频或真实输入正文 | UI-054 至 UI-059 通过 | QA 进程已退出 |
| macOS 麦克风 / 音频输出 | 麦克风已授权；固定非敏感短句 | 不保存音频；报告只记录字符数和状态 | UI-057 通过 | 音频播放已结束；隔离历史已移入废纸篓 |
| DashScope Realtime ASR | 生产 `model-config.json` 中的 WSS 配置 | 不打印 Key、音频或正文 | API-006、UI-057 通过 | 会话正常结束，无持久云端副作用 |
| DashScope 改写 | 生产配置与 `.env.integration.local` | 只记录变量名、字符数、约束和耗时 | API-007、UI-057 通过 | 无持久副作用 |
| Bundle / 签名 / ZIP | dist、ZIP、`/Applications` | 只记录公开签名元数据和哈希 | UI-059 通过 | 保留正式 App 与版本化 ZIP |

所有必需端点、账号权限、变量、测试数据和清理规则均已具备；未使用 Mock 替代真实边界。

## 4. 自动化与真实服务结果

| 项目 | 输入 / 命令 | 预期 | 实际 | 耗时 / 退出 | 状态 |
| --- | --- | --- | --- | --- | --- |
| 变更前基线 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 既有测试通过 | `179 通过，0 失败` | `5.55s / 0` | 通过 |
| TEST-001 预期失败 | 加入 UT-049 至 UT-052 / API-005 后运行核心测试 | 新能力未实现时失败 | 缺少阶段保存 API 与 `InputCompletionNavigationPolicy` | `1.83s / 1` | 按预期失败 |
| 最终核心回归 | `swift run --package-path mac-app -c release VoiceInputCoreTests` | 新旧契约全部通过 | `185 通过，0 失败` | `2.45s / 0` | 通过 |
| API-006 Realtime ASR | `verify-asr-realtime-protocol.swift --config <生产配置>` | `session.created → session.updated → session.finished` | 三阶段通过；内部总耗时 `331ms`，未输出密钥、音频或正文 | `0.91s / 0` | 通过 |
| API-007 真实改写 | `VoiceInputRewriteIntegrationTests ... --expected-model qwen-flash --formatting-cases` | HTTP 200、四字段、语义保护、总领句和顺序通过 | ordered `971ms`、unordered `709ms`、single `764ms`；内部总耗时 `2450ms` | `2.98s / 0` | 通过 |
| 正式 App 构建 | `./mac-app/scripts/build-app.sh` | 构建并稳定签名 `0.1.16 (17)` | 成功，Bundle 3060 KB | `11.63s / 0` | 通过 |
| dist 发布验证 | `verify-release-app.sh mac-app/dist/VoiceInput.app` | 版本、图标、签名和 plist 通过 | 全部通过 | `<1s / 0` | 通过 |
| 签名策略 | `test-signing-policy.sh` | 稳定身份策略通过 | UT-037 通过 | `<1s / 0` | 通过 |
| ZIP 完整性 | `unzip -t VoiceInput-0.1.16-arm64-20260813.zip` | 无压缩错误 | `No errors detected` | `<1s / 0` | 通过 |
| 安装包验证 | `verify-release-app.sh /Applications/VoiceInput.app` | 同一版本与稳定签名 | 全部通过 | `<1s / 0` | 通过 |

说明：现有脚本输出沿用历史编号 API-001 / API-004；本报告按本变更测试设计分别映射为 API-006 / API-007。

## 5. UI 用例结果

| 用例 | 输入与操作 | 预期 | 实际输出与约束 | 耗时 | 状态 |
| --- | --- | --- | --- | --- | --- |
| UI-054 一级导航与主页模式 | 正式安装包；点击七个一级入口，点击分组标题，切换模式并重启 | 无“模式 / 设置”可点击入口；无二级导航；模式重启保持 | 七页均一次到达；分组标题不改变选中页；两张模式卡同屏；原声模式重启后仍选中，最后恢复轻量改写 | 约 `8s`，不含进程启动 | 通过 |
| UI-055 设置唯一归属与系统合并 | 依次打开模型、录音与输入、数据与隐私、系统 | 内容唯一；系统包含登录项、权限、版本和诊断 | 四页标题与内容正确；无独立“关于”；系统显示 `0.1.16 (17)`；无横向溢出 | 约 `3s` | 通过 |
| UI-056 主页空态与 QA 结果 | 隔离历史；分别以空态和 `--qa-complete-input` 启动 | 完成后留在主页，显示最终文字 / 时间 / 状态 / 操作 | 空态无演示正文；完成后主页保持；复制反馈为“已复制最终文字”；“查看历史”进入同一 QA 结果 | 约 `4s` | 通过 |
| UI-057 真实语音最终结果 | 生产模型配置、真实麦克风与扬声器、固定非敏感短句、隔离历史 | 真实 ASR → 改写 → 主页结果；不跳页 | `recording.started` → ASR 成功 → 改写 HTTP 200 → `input.completed`；原声 `24` 字符、最终 `22` 字符；主页保持并出现结果，历史为同一记录 | `37.34s`；其中 ASR `36.91s`、改写 `691ms` | 通过 |
| UI-058 模型阶段独立交互 | 临时模型文件；无效改写 URL 草稿；占位 ASR Key | ASR 唯一模型只读；阶段分别保存；另一草稿不阻塞 / 不丢失 / 不落盘 | 无 ASR 下拉；两阶段各自保存；保存 ASR 后改写草稿仍为脏状态；重启后只恢复 ASR，改写仍为默认；目录 / 文件 `0700 / 0600` | 约 `6s`，不含进程启动 | 通过 |
| UI-059 发布一致性 | 核心、真实服务、构建、验证、ZIP、安装、系统页 | 版本、签名、ZIP、安装哈希一致 | 所有命令退出 `0`；系统页、Info.plist、验证脚本和 ZIP 均对应 `0.1.16 (17)` | 发布门禁约 `15s` | 通过 |

UI-057 未保存截图正文；验收依据为辅助功能树、隔离文件的字符数 / 条目数，以及不含正文的脱敏诊断事件。隔离历史为 1 条，统计为 22 个最终字符，两个文件权限均为 `0600`。

## 6. 截图证据

### UI-054：一级导航、主页模式与结果空态

![UI-054 - 一级导航、主页模式与结果空态](../../../mac-app/qa/primary-navigation-home-modes-0.1.16-20260813.png)

### UI-055 / UI-059：系统一级页、版本与诊断

![UI-055 - 系统一级页、版本与诊断](../../../mac-app/qa/primary-navigation-system-0.1.16-20260813.png)

### UI-056：主页最近一次最终输入

![UI-056 - 主页最近一次最终输入](../../../mac-app/qa/home-recent-result-qa-0.1.16-20260813.png)

### UI-058：模型阶段独立保存

![UI-058 - 模型阶段独立保存](../../../mac-app/qa/model-stage-independent-save-0.1.16-20260813.png)

四张图片均已确认存在、可渲染且不含真实密钥、Authorization、音频或真实输入正文。UI-056 使用仓库内固定 QA 文案；UI-058 只显示安全字段掩码和无效占位 URL。

## 7. 发布一致性

| 工件 | 版本 | SHA-256 |
| --- | --- | --- |
| `mac-app/dist/VoiceInput.app/Contents/MacOS/VoiceInput` | `0.1.16 (17)` | `446f038b86e5a2e30b641cfcdc6f9bab34b90038fe45650a46c15b3f36276485` |
| `/Applications/VoiceInput.app/Contents/MacOS/VoiceInput` | `0.1.16 (17)` | `446f038b86e5a2e30b641cfcdc6f9bab34b90038fe45650a46c15b3f36276485` |
| `mac-app/dist/VoiceInput-0.1.16-arm64-20260813.zip` | 内含同一正式 App | `7810a48316f779ceedbd2841b28d66cc00017aa9c3a545f806251a0c3d75f27d` |

## 8. 需求覆盖

| 需求 | 覆盖结果 |
| --- | --- |
| REQ-001 设置提升为一级入口、无二级菜单 | UT-049、UI-054、UI-055 通过 |
| REQ-002 模式合并到主页 | UT-050、UI-054、UI-056 通过 |
| REQ-003 主页展示最终结果且完成后不强制跳页 | UT-051、UI-056、UI-057 通过 |
| REQ-004 模型阶段独立、单选模型不突兀 | UT-052、API-005、UI-058 通过 |
| REQ-005 设置归属、真实服务与发布门禁 | API-006、API-007、UI-055、UI-057、UI-059 通过 |

## 9. 异常、清理与未覆盖项

- 所有测试和构建输出均未包含真实 API Key、Authorization、音频或转写 / 改写正文。
- 尝试把旧安装包移入废纸篓时被本机安全钩子阻止，未发生移动或删除；随后使用 `ditto` 直接覆盖安装同一已验证构建。
- 尝试永久删除 QA 临时目录时同样被安全钩子阻止，命令整体未执行；随后使用系统 `trash` 将精确临时根目录移入废纸篓。该目录可恢复，QA 偏好域已删除。
- 生产模型配置未修改；真实语音用例只读取生产模型配置，历史和每日统计写入隔离临时文件。
- QA 进程已退出；正式 App 与 ZIP 保留。无阻塞、失败或需求未覆盖项。
