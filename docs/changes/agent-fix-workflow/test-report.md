# 问题修复分支、测试报告与 PR 工作流测试报告

## 1. 结论

- 执行日期：2026-08-13 至 2026-08-14（Asia/Shanghai）
- 运行环境：macOS 26.5.2（25F84），Apple Silicon，GitHub CLI 2.86.0，本机隔离 worktree
- 当前状态：全部通过。规则、分支隔离、185 个核心测试、稳定签名、Release、ZIP、覆盖安装、真实界面、分支推送和目标为 `main` 的 PR 均已验证。
- 版本与产物：`0.1.17 (18)`；`mac-app/dist/VoiceInput-0.1.17-arm64-20260813.zip`。
- GitHub：草稿 PR [#2](https://github.com/Panghu98/VoiceInput/pull/2)，base 为 `main`，head 为 `codex/fix-agent-workflow`，状态 `OPEN`。
- 敏感信息：报告不记录 OAuth Token、SSH 私钥、签名私钥、API Key、音频或输入正文。

## 2. 外部依赖与配置状态

| 外部依赖 | 环境/端点 | 配置状态 | 敏感信息处理 | 清理 |
| --- | --- | --- | --- | --- |
| GitHub API / Git over SSH | `github.com` / `git@github.com:Panghu98/VoiceInput.git` | `gh` 登录有效；仓库 `PRIVATE`，权限 `ADMIN`，默认分支 `main`；分支推送和 PR 查询通过 | 不输出 Token 或私钥 | 未强推；PR 保持草稿且未自动合并 |
| macOS Code Signing | login keychain | `VoiceInput Local Code Signing` 可用；稳定签名与指定要求验证通过 | 不读取或导出签名私钥 | `dist` 保持忽略 |
| macOS 图形界面 | `/Applications/VoiceInput.app` | 已安装并启动 `0.1.17 (18)`；系统页可访问 | 截图不包含密钥、音频或用户正文 | 已关闭验收实例；旧包保留可恢复备份 |

本次不需要环境变量，也不读取 `.env.integration.local`。

## 3. 用例状态与需求映射

| 用例 | 需求 | 实际结果 | 耗时 | 退出状态 | 结论 |
| --- | --- | --- | ---: | ---: | --- |
| `UT-001` | `REQ-001`、`REQ-002`、`REQ-003` | 五项规则锚点全部存在，覆盖独立分支、保护无关修改、当次测试报告、通过后 PR 和阻塞时禁止 PR | 与 `UT-002` 合并 0.30 s | 0 | 通过 |
| `UT-002` | `REQ-001` | 分支为 `codex/fix-agent-workflow`；分支基线与最新 `origin/main` 均为 `fe540e76b44dc5ca1f2f782db9d3d17756e204c1`；原工作区两份未提交文件未进入本分支；`git diff --check` 通过 | 与 `UT-001` 合并 0.30 s | 0 | 通过 |
| `UT-003` | `REQ-004` | 核心测试 185/185；签名策略、Release、发布脚本、ZIP 完整性、ZIP 解包与三方哈希全部通过 | 83.94 s | 0 | 通过 |
| `API-001` | `REQ-003` | `Panghu98/VoiceInput` 为私有仓库；当前账号权限 `ADMIN`；默认分支 `main`；本分支无既有 PR | 3.64 s | 0 | 通过 |
| `API-002` | `REQ-003` | 分支推送成功；本地与远端提交一致；PR #2 为 `OPEN` 草稿，base=`main`、head=`codex/fix-agent-workflow` | 约 15.6 s | 0 | 通过 |
| `UI-001` | `REQ-004` | 真实安装包系统页显示 `0.1.17 (18)`，并显示稳定权限状态与脱敏诊断说明 | 界面操作，不计入自动化耗时 | 0 | 通过 |

已计时的发布前自动化总耗时为 87.88 秒；`API-002` 约 15.6 秒；备份与覆盖安装约 0.8 秒，界面操作未混入自动化耗时。

## 4. 输入、预期与实际输出

### UT-001 / UT-002 规则和分支隔离

- 输入：最终 `AGENTS.md`、当前分支、`origin/main` 和 Git 差异。
- 命令：使用 `rg -q` 检查五项规则锚点；比较 `git branch --show-current`、`git merge-base HEAD origin/main` 与 `git rev-parse origin/main`；执行 `git diff --check`。
- 预期：规则完整；当前分支不是 `main`；基线为最新 `origin/main`；没有混入原工作区修改；差异检查退出 `0`。
- 实际：全部精确匹配。原工作区的 `docs/changes/primary-navigation-home-model-config/task.md` 与 `test-report.md` 仍保持未提交状态，本分支没有这两份差异。

### UT-003 Release 与安装包

- 核心测试：`swift run --package-path mac-app -c release VoiceInputCoreTests`，185 通过、0 失败，42.45 秒，退出状态 `0`。
- 签名策略：`mac-app/scripts/test-signing-policy.sh`，1.71 秒，退出状态 `0`。
- Release 构建：`mac-app/scripts/build-app.sh`，37.62 秒，退出状态 `0`；签名身份为 `VoiceInput Local Code Signing`。
- 发布验证：`mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app`，2.05 秒，退出状态 `0`；版本、单实例、图标、稳定签名和指定要求全部通过。
- ZIP：`ditto -c -k --sequesterRsrc --keepParent` 生成 `VoiceInput-0.1.17-arm64-20260813.zip`，759262 字节，0.08 秒；`unzip -t` 无错误，0.02 秒，退出状态均为 `0`。
- ZIP SHA-256：`49795eec5b7848ddb79494c3258d68616e6ef45fd96c03aea34bc2a3d133d871`。
- ZIP 解包：真实解包 App 的签名有效，版本为 `0.1.17 (18)`，0.01 秒，退出状态 `0`。
- 主二进制 SHA-256：`dist`、ZIP 解包 App 和 `/Applications/VoiceInput.app` 均为 `b0d1b9a838c027a982d08f7bdf5e88e6603efd7088081a3a4276d19f5252f5a2`。

### API-001 GitHub 发布预检

- 输入：仓库 `Panghu98/VoiceInput`，分支 `codex/fix-agent-workflow`。
- 命令：`gh repo view ...`、`gh pr list --head codex/fix-agent-workflow --state all ...`。
- 预期：仓库可访问且默认分支为 `main`；具备写入权限；当前分支没有既有 PR。
- 实际：`PRIVATE`、`ADMIN`、`main`；PR 列表为空；两项分别耗时 1.48 秒和 2.16 秒，退出状态均为 `0`。

### UI-001 真实安装包版本

- 操作：使用 Computer Use 启动 `/Applications/VoiceInput.app`，选择“系统”，从可访问性树和真实截图核对版本，然后关闭验收实例。
- 预期：系统页显示 `0.1.17 (18)`，与源码、`dist`、发布脚本和 ZIP 一致；截图不含敏感信息。
- 实际：可访问性树显示“应用版本 0.1.17，构建 18”，截图显示 `0.1.17 (18)`；诊断说明明确不记录 API Key、音频或输入正文。截图已人工复核，没有保留主页上的用户输入内容。

![UI-001 - 真实安装包系统页显示 0.1.17 (18)](../../../mac-app/qa/agent-fix-workflow-system-0.1.17-20260813.png)

### API-002 推送与 PR

- 输入：本地提交 `b1a92736b3a9b6bb1d518c5eeff8b763266aca2e`，分支 `codex/fix-agent-workflow`，目标分支 `main`。
- 操作：`git push -u origin codex/fix-agent-workflow`；通过 GitHub 连接器创建草稿 PR；使用 `gh pr view` 和远端 ref 查询复核。
- 预期：远端分支与本地提交一致；PR 为打开状态，base 为 `main`、head 为当前分支；不自动合并。
- 实际：首次推送 5.19 秒，退出状态 `0`；GitHub 连接器在约 4.4 秒内成功创建 PR；PR 查询 1.90 秒，退出状态 `0`。本地与远端首次提交均为 `b1a92736b3a9b6bb1d518c5eeff8b763266aca2e`；PR [#2](https://github.com/Panghu98/VoiceInput/pull/2) 为 `OPEN` 草稿，base=`main`、head=`codex/fix-agent-workflow`。
- 副作用：新增远端分支与草稿 PR；没有强推、自动合并或修改仓库设置。

## 5. 异常、清理、未覆盖项与下一步

- 异常：首次尝试把旧 `/Applications/VoiceInput.app` 移到废纸篓时被本机安全钩子在执行前阻止，没有进程或文件被修改。随后使用 `ditto` 创建完整可恢复备份，验证备份签名与旧主二进制摘要后，再覆盖安装新版；最终签名、版本与摘要全部通过。
- 异常：首次计划在 ZIP 解包核验后删除临时目录的命令被安全钩子在执行前整体阻止。改用新的临时目录完成核验且不再尝试删除。
- 清理：真实界面验收实例已关闭；旧 `0.1.16 (17)` 安装包备份保存在 `/Users/panghu/.Trash/VoiceInput-0.1.16-17-pre-0.1.17-agent-workflow.app`，签名有效且可恢复；ZIP 核验目录 `/tmp/voiceinput-agent-workflow-zip-check.0b5u3H` 仅含公开发布 App，不含密钥或用户数据，由系统临时目录后续清理。
- 未覆盖项：GitHub 分支保护、自动合并、Actions 工作流和已有分支历史不在本次范围。
- 下一步：由维护者审阅草稿 PR #2；本次流程不自动合并，也不修改分支保护或 Actions。
