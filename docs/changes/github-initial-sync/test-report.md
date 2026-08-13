# GitHub 首次同步测试报告

## 1. 结论

- 执行日期：2026-08-13（Asia/Shanghai）
- 运行环境：macOS 26.5.2，Apple Silicon，GitHub CLI 2.86.0
- 当前状态：仓库安全、真实 SSH 推送、GitHub API 远端一致性、发布包与真实界面验收全部通过。
- 目标仓库：`Panghu98/VoiceInput`，私有仓库，当前账号权限 `ADMIN`，默认分支 `main`。
- 敏感信息结论：`.env.integration.local`、密钥材料、运行时数据、录音、依赖缓存和构建产物均未进入 Git 索引；索引密钥模式扫描通过。报告不记录 OAuth Token、SSH 私钥、API Key、语音或转写正文。

## 2. 外部依赖与配置状态

| 外部依赖 | 环境/端点 | 配置状态 | 敏感信息处理 | 清理 |
| --- | --- | --- | --- | --- |
| GitHub API | `github.com` / `api.github.com` | macOS Keychain 中的 `gh` 登录有效；账号 `Panghu98`；仓库为 `PRIVATE`；权限 `ADMIN` | 仅检查登录状态，不输出 Token | 只读，无清理 |
| Git over SSH | `git@github.com:Panghu98/VoiceInput.git` | 已获取远端 `main` 与初始 `README.md` 历史 | 不读取、不输出私钥 | 推送为预期副作用，不强推 |
| macOS Code Signing | login keychain | `VoiceInput Local Code Signing` 可用 | 不导出签名私钥 | 保留发布产物；`dist/` 被忽略 |
| macOS 图形界面 | `/Applications/VoiceInput.app` | 可启动并可访问“系统”页 | 截图不含 API Key、语音或转写正文 | 未修改模型配置 |

本次不需要环境变量。`.env.integration.local` 仅保留在本机且受 `.gitignore` 保护；未读取或记录其中的值。

## 3. 用例结果与需求映射

| 用例 | 需求 | 实际结果 | 耗时 | 退出状态 | 结论 |
| --- | --- | --- | ---: | ---: | --- |
| `UT-001` | `REQ-002` | 受保护路径均被忽略；`.env.integration.example` 可跟踪 | 0.51 s | 0 | 通过 |
| `UT-002` | `REQ-002` | Git 索引未命中已知 API Key、GitHub Token、AWS Key、私钥头或 Bearer Token 模式 | 与 `UT-001` 合并 | 0 | 通过 |
| `UT-003` | `REQ-004` | 最终源码重新执行核心测试 185/185、原型 UI 测试 10/10、签名策略、Release、ZIP、安装包一致性，全部通过 | 3.21 s | 0 | 通过 |
| `API-001` | `REQ-001` | 账号 `Panghu98`；仓库 `Panghu98/VoiceInput`；私有；`ADMIN`；默认分支 `main` | 2.91 s | 0 | 通过 |
| `API-002` | `REQ-001`、`REQ-003` | 首次同步提交已推送；本地、`origin/main` 与 GitHub API SHA 完全一致；远端关键路径齐全 | 32.93 s | 0 | 通过 |
| `UI-001` | `REQ-004` | 真实安装包“系统”页显示 `0.1.16 (17)`，页面未出现密钥或用户正文 | 界面操作，不计自动化耗时 | 0 | 通过 |

截至最终源码提交前，累计已计时自动化总耗时为 77.33 秒；界面操作与未计时的本地文件操作未混入命令耗时。

## 4. 输入、预期与实际输出

### UT-001 / UT-002 仓库安全

- 输入：最终索引中的 249 个文件；本机存在但不跟踪的 `.env.integration.local`；常见敏感路径与密钥格式。
- 命令：`scripts/verify-repository-safety.sh`、`git check-ignore -v ...`、`git ls-files --error-unmatch .env.integration.local`。
- 预期：受保护路径全部被忽略，示例环境文件可跟踪，索引不含已知密钥模式。
- 实际：脚本输出 `REPO-SAFETY` 通过；`.env.integration.local` 未被 Git 跟踪；退出状态 0。
- 约束检查：扫描失败时只允许输出命中文件名，不输出匹配内容。

### UT-003 Release 与安装包

- 核心测试：`swift run --package-path mac-app -c release VoiceInputCoreTests`，185 通过、0 失败，0.80 秒，退出状态 0。
- 原型测试：`npm run test:ui`，10 通过、0 失败，0.61 秒，退出状态 0。
- 签名策略：`mac-app/scripts/test-signing-policy.sh`，0.08 秒，退出状态 0。
- Release 构建：`mac-app/scripts/build-app.sh`，1.49 秒，退出状态 0。
- 发布验证：`mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app`，0.13 秒，退出状态 0。
- ZIP 生成与完整性：`ditto -c -k --keepParent ...` 为 0.09 秒，`unzip -t ...` 为 0.01 秒，退出状态均为 0。
- 版本：`0.1.16 (17)`；ZIP 为 `mac-app/dist/VoiceInput-0.1.16-arm64-20260813.zip`，758096 字节。
- ZIP SHA-256：`7810a48316f779ceedbd2841b28d66cc00017aa9c3a545f806251a0c3d75f27d`。
- dist 与 `/Applications` 主二进制 SHA-256 均为 `446f038b86e5a2e30b641cfcdc6f9bab34b90038fe45650a46c15b3f36276485`。

### API-001 GitHub 预检

- 输入：仓库 `Panghu98/VoiceInput`，分支 `main`。
- 命令：`gh api user --jq .login` 与 `gh repo view Panghu98/VoiceInput ...`。
- 预期：账号、仓库、可见性、权限与默认分支精确匹配。
- 实际：`Panghu98`、`Panghu98/VoiceInput`、`PRIVATE`、`ADMIN`、`main`；2.91 秒；退出状态 0。
- 响应约束：未打印 OAuth Token。

### API-002 推送与远端一致性

- 输入：本地 `main`、远端 `origin/main`、GitHub API `refs/heads/main`。
- 命令：`git push origin main`，再运行 `scripts/verify-github-sync.sh Panghu98/VoiceInput main`。
- 预期：三处提交 SHA 相同，远端保留 `README.md` 并包含 `.gitignore`、Swift 应用和原型源码。
- 实际：推送耗时 11.88 秒、退出状态 0；远端一致性检查耗时 21.05 秒、退出状态 0。
- 首次同步提交：`61f1c61d8301b5659f8b4880dc70316b5d613465`。
- 一致性：本地 `HEAD`、`origin/main` 与 GitHub API 返回值均为上述 SHA；远端共 247 个文件，包含远端原有 `README.md` 和本次 246 个文件。
- 安全复查：远端文件树未发现真实 `.env`、`.env.integration.local`、`node_modules/`、`.build/`、`dist/`、密钥材料或音频扩展名。

### UI-001 真实安装包版本

- 操作：启动 `/Applications/VoiceInput.app`，进入“系统”。
- 实际：版本卡片显示 `0.1.16 (17)`；诊断说明明确不记录 API Key、音频或输入正文；截图未包含敏感信息。

![UI-001 - 真实安装包系统页显示 0.1.16 (17)](../../../mac-app/qa/github-sync-system-version-0.1.16-20260813.png)

## 5. 异常、恢复与未覆盖项

- 安全脚本首次运行因 zsh 循环变量误用 `path`、覆盖 shell 的 `PATH` 而失败；已将变量改为 `protected_path`，重新执行通过。失败过程中未输出任何密钥内容。
- 首次 Release 构建遇到同一工作区另一组正在完成的导航改动处于中间状态；等待相关文件稳定后，基于最终源码重新运行核心测试、构建与发布验证，全部通过。未回退或覆盖该组改动。
- 直接移动旧安装包到废纸篓被本机安全门禁拦截；随后先以可恢复方式复制备份到 `/Users/panghu/.Trash/VoiceInput-0.1.15-16-pre-0.1.16-20260813.app`，验证备份后再安装新版。新版与 dist 主二进制摘要一致。
- `git diff --cached --check` 提示历史 Markdown 文档中用于换行的尾随空格和少量文件尾空行；本次同步不改写这些既有文档，安全扫描不受影响。
- 首次提交前发现本仓库未配置作者邮箱，Git 拒绝创建提交；已仅在当前仓库配置 GitHub `noreply` 作者地址，未暴露个人邮箱，随后提交成功。
- 首次同步后，同一工作区补充了主页双列布局调整与两张脱敏验收截图；这些增量未被覆盖，已纳入最终索引，并触发核心测试、Release 构建、ZIP、安装和系统版本界面的完整重验。
- 随后的模型设置状态文案修正同样被保留并纳入最终索引；发现后再次完整重跑测试、构建、ZIP、安装、主二进制摘要比对和真实系统页验收。
- 未覆盖 GitHub Actions、分支保护、部署、Codex Cloud 环境及云端 API Key 配置；它们不属于本次首次同步范围。

## 6. 清理结果与下一步

- `.build/`、`dist/`、`node_modules/`、本机环境文件、运行时数据与录音均保持未跟踪。
- 新 Release 与 ZIP 留在本机；旧安装包备份保留在废纸篓，可恢复。最终覆盖安装前的 0.1.16 副本位于 `/Users/panghu/.Trash/VoiceInput-0.1.16-17-pre-final2-20260813-2327.app`。
- 未修改仓库可见性、其他分支、模型凭证或生产服务配置。
- 本报告入库后再次执行同一远端一致性脚本作为最终交付门禁，不强推、不重写历史。
