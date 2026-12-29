# GitHub 正式版检查与发布验证

## 外部依赖及测试数据

| 用例 | 真实依赖、用途和环境 | 数据、权限、变量与敏感性 | 清理和验收 |
| --- | --- | --- | --- |
| GH1 | GitHub 公共 REST API，HTTPS GET https://api.github.com/repos/Panghu98/VoiceInput/releases/latest 读取最新正式 Release，仓库已通过 GitHub 连接器核对为 public | 匿名请求，不使用账号、令牌、应用配置、设备 ID 或音频，不向服务发送本机版本。输入为公开 tag_name 和本地 Bundle 短版本 | 临时会话不写入磁盘。实测读取、比较、找到新版和相同或本地领先。请求失败或标签无效时不能误报最新 |
| UT1 | SwiftPM、Swift 测试，版本比较与错误处理 | 合成 v0.1.9、0.1.10、同版、新旧反向、无效和失败响应。本机普通用户，无变量 | 保留源码和测试，清理临时产物 |
| UI1 | AppKit、SwiftUI 与 macOS，声流设置的「关于」页和正式窗口。辅助功能和屏幕读取使用现有权限 | 本机安装版 0.1.87、内部 87。只读取无敏感内容的屏幕区域。可使用独立进程、临时 CFFIXED_USER_HOME 加载生产视图。禁止抢占焦点、输入、录音 | 校验版本单行、检查中、成功和失败、重试与链接。离屏测试单列，正式 UI 无法无干扰操作时标记阻塞。保留去敏证据 |
| R1 | 本地钥匙串、codesign、Swift Release、ditto、ZIP、/Applications、LaunchServices 与 Spotlight | VOICEINPUT_SIGNING_IDENTITY 仅指定 VoiceInput Local Code Signing，私钥不导出。核对原版 0.1.86/86 和 0.1.87/87 的版本、资源、哈希及签名 | 确认旧进程空闲后停止，仅清理已验证的旧构建，保留私人数据和 Git 记录。安装后后台冷启动，启动事件、运行路径、版本、签名和主文件 SHA-256 一致 |
| GH2 | GitHub Panghu98/VoiceInput，git origin、gh CLI、api.github.com 与 GitHub Releases 上传和回下载 | 已授权的本机 gh 和 Git 凭据、仓库 Contents 写权限。仅发布用户指定的正式标签和干净安装包，核对公开范围。认证由现有工具管理，无新增环境变量。不记录凭据、设备信息、音频及个人配置 | 核对既有发布、防止覆盖，预检待发布内容和包，正式发布后回下载并对照 SHA-256 与最新标签。保留指定 Release，临时下载和校验目录删除。不修改默认分支或仓库可见性 |

## 判定
仅用户主动点击发起检查。按数字分段比较，区分相同、GitHub 有更新、本机领先、无法判断。读取失败允许重试。检查不自动安装。真实接口、发布包和正式 UI 分别记录，不能互相替代。

## 用户确认的发布范围

公开发布两个版本。v0.1.86 使用已验证的原始 ZIP；v0.1.87 包含原有两项优化与手动检查功能，设为 Latest。每个 Release 都附 SHA256SUMS.txt。只推送对应标签，保留 main 及功能、修复分支的现状。
