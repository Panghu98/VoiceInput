# GitHub 首次同步测试设计

## 1. 范围

- 需求：
  - `REQ-001`：使用已认证的 GitHub CLI 将本地仓库同步到私有仓库 `Panghu98/VoiceInput`。
  - `REQ-002`：真实环境文件、API Key、签名材料、本地语音、运行时数据、依赖与构建产物不得进入 Git 索引或远端仓库。
  - `REQ-003`：推送后远端 `main` 必须与本地 `HEAD` 完全一致，并保留远端初始 `README.md` 历史。
  - `REQ-004`：仓库配置变更必须生成、验证并安装新版本 Release，界面版本与构建元数据一致。
- 输入：当前工作区、目标仓库 URL、现有本机 GitHub CLI 认证和本机代码签名身份。
- 不在范围：修改 GitHub 仓库可见性、分支保护、Actions、部署环境或云端 API Key。

## 2. 需求追踪

| 需求 | 风险 | 用例 |
| --- | --- | --- |
| `REQ-001` | CLI 未安装、账号错误、权限不足、SSH 推送失败 | `API-001`、`API-002` |
| `REQ-002` | `.env.integration.local`、构建缓存、录音或真实密钥被提交 | `UT-001`、`UT-002` |
| `REQ-003` | 远端落后、分支或仓库指向错误、初始历史被覆盖 | `API-002` |
| `REQ-004` | 版本号、ZIP、安装包、验证脚本或设置页不一致 | `UT-003`、`UI-001` |

## 3. 外部依赖矩阵

| 外部依赖 | 用途 | 环境/端点 | 账号或数据 | 权限 | 所需变量 | 敏感性 | 确认状态 | 副作用与清理 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| GitHub API | 查询账号、仓库、权限和远端提交 | `github.com` / `api.github.com` | `Panghu98/VoiceInput` | `ADMIN` | 无；凭证由 `gh` 的 macOS Keychain 管理 | OAuth Token 敏感，禁止输出 | 已通过 `gh auth status` 与仓库查询确认 | 只读查询，无清理项 |
| GitHub Git over SSH | 获取远端初始历史并推送 `main` | `git@github.com:Panghu98/VoiceInput.git` | `main` | 写入仓库 | 无；SSH 凭证由本机代理/Keychain 管理 | 私钥敏感，禁止读取或输出 | 已通过远端获取确认 | 新增提交；如需回退应使用新的回退提交，不重写远端历史 |
| macOS Code Signing | 构建稳定签名 Release | 本机 login keychain | `VoiceInput Local Code Signing` | 代码签名私钥可用 | `VOICEINPUT_SIGNING_IDENTITY` 可选 | 私钥敏感，禁止导出 | 构建时验证 | 生成 `dist` 产物并安装 App；产物由 `.gitignore` 排除 |
| macOS 图形界面 | 验证真实安装包设置页版本 | `/Applications/VoiceInput.app` | “设置 → 系统” | 当前图形会话可操作 | 无 | 截图不得包含密钥或用户正文 | 执行时确认 | 保留脱敏截图证据 |

## 4. 用例

### UT-001 忽略规则保护本机敏感路径

- 目标：证明真实环境文件、签名材料、录音、运行时数据和生成目录不会进入 Git。
- 前置条件：`.gitignore` 已更新；`.env.integration.local` 保留在本机。
- 步骤：执行 `scripts/verify-repository-safety.sh`，并使用 `git check-ignore -v`核对关键路径。
- 预期：所有受保护路径均被忽略；`.env.integration.example` 不被忽略；退出状态为 `0`。
- 自动化目标：`scripts/verify-repository-safety.sh`。

### UT-002 Git 索引密钥模式扫描

- 目标：证明待提交文本不含常见真实 API Key、GitHub Token、AWS Access Key 或私钥头。
- 前置条件：本次文件已加入 Git 索引。
- 步骤：运行 `scripts/verify-repository-safety.sh`。
- 预期：仅输出通过摘要，不输出任何匹配值；退出状态为 `0`。
- 自动化目标：`scripts/verify-repository-safety.sh`。

### UT-003 Release 自动验证

- 目标：证明核心测试、新版 Release、签名、ZIP 与安装包一致。
- 步骤：运行核心测试、`mac-app/scripts/build-app.sh`、`mac-app/scripts/verify-release-app.sh`、ZIP 完整性检查和主二进制 SHA-256 比对。
- 预期：全部退出状态为 `0`；版本为 `0.1.16 (17)`；ZIP 名称包含 `0.1.16`；dist 与安装主二进制摘要一致。
- 自动化目标：仓库既有测试与发布脚本。

### API-001 GitHub 账号与目标仓库预检

- 目标：确认 CLI 版本、当前账号、目标仓库可见性、权限和默认分支。
- 命令：`gh --version`、`gh api user --jq .login`、`gh repo view Panghu98/VoiceInput --json nameWithOwner,visibility,viewerPermission,defaultBranchRef`。
- 脱敏输入：仓库名 `Panghu98/VoiceInput`；不输出 OAuth Token。
- 预期输出：账号 `Panghu98`、仓库 `Panghu98/VoiceInput`、`PRIVATE`、`ADMIN`、默认分支 `main`。
- 响应约束：字段必须存在并精确匹配；每条命令及总耗时均记录；退出状态为 `0`。
- 副作用：无。

### API-002 推送与远端一致性

- 目标：通过真实 SSH 推送完成同步，并由 GitHub API 校验远端提交。
- 命令：`git push origin main`，随后执行 `scripts/verify-github-sync.sh Panghu98/VoiceInput main`。
- 脱敏输入：仓库名和分支名；不输出 SSH 私钥或 OAuth Token。
- 预期输出：本地 `HEAD`、`origin/main` 和 GitHub API 的 `refs/heads/main` SHA 完全相同；远端包含 `README.md`、`.gitignore` 与应用源码。
- 响应约束：仓库、分支、可见性、权限、40 位 SHA 和关键路径必须匹配；记录推送与验证耗时、退出状态。
- 副作用：远端 `main` 新增本次同步提交；不创建或删除其他分支。
- 清理：无自动清理；失败时不强推，修正后追加提交。

### UI-001 安装包设置页版本

- 目标：使用真实安装的 App 确认“设置 → 系统”显示 `0.1.16 (17)`。
- 前置条件：同一 dist 构建已安装到 `/Applications/VoiceInput.app`。
- 操作：启动安装包，打开设置页与“系统”分类，观察版本文本。
- 检查点：页面显示 `0.1.16 (17)`，且不出现 API Key、转写正文或其他敏感信息。
- 证据：截图保存在 `mac-app/qa/`，并在 `test-report.md` 对应用例下以内嵌 Markdown 图片呈现。
- 清理：关闭设置窗口；不修改模型配置。

## 5. 证据与明确不覆盖

- 保留：脱敏命令输出、退出状态、单用例和总耗时、提交 SHA、ZIP 路径与摘要、UI 截图。
- 不保留：OAuth Token、SSH 私钥、API Key、`.env.integration.local` 内容、语音或转写正文。
- 不覆盖：GitHub Actions、分支保护和 Codex Cloud 环境配置；这些不属于本次首次同步。
