# 0.1.88 声流应用内更新验收

所有用例均在 macOS 的后台运行。只使用公开发布信息和临时安装副本，不使用测试账号、录音、输入内容或真实模型服务。网络不通、授权不足或无法在后台安全操作时记录阻塞。

|用例|依赖、端点与用途|数据、权限与变量|清理与预期|
|---|---|---|---|
|API|公开 GET https://api.github.com/repos/Panghu98/VoiceInput/releases/latest 及 releases，读取最新正式版本与版本记录|匿名只读，测试 0.1.87、0.1.88 和更高版本，无变量|不缓存凭据，比较数值版本，只接受正式版和指定安装包|
|PKG|SwiftPM、系统钥匙串 codesign、ditto、hdiutil，构建验证 Release|本机签名身份 VOICEINPUT_SIGNING_IDENTITY 为 VoiceInput Local Code Signing，签名权限，私钥只留在钥匙串|保留本地最新版 ZIP、DMG 和应用，验证签名、版本、归档完整性与哈希|
|UP|URLSession、CryptoKit、磁盘映像、系统签名验证和本机文件系统，下载 https://github.com/Panghu98/VoiceInput/releases/download/v0.1.88/VoiceInput-0.1.88-macOS.dmg|匿名只读，无账号或变量。临时目录中使用签名的旧版副本和真实新包，验证版本、哈希、签名、拒绝异常包和替换|只读挂载，不打开 Finder，卸载并清理临时副本。错误须保留旧版|
|UI|AppKit、SwiftUI、NSWorkspace 与屏幕读取，验证关于、菜单和更新状态|隔离渲染使用临时 CFFIXED_USER_HOME，无用户数据。实机仅后台读取本次安装可见窗口，需已有屏幕读取权限|保留无敏感信息的截图，删除临时数据，禁止激活或点击前台窗口|
|INST|/Applications/VoiceInput.app、LaunchServices、Spotlight，本机安装和后台重启|需安装目录写权限，仅在旧进程空闲时停止。只核对版本、摘要和启动结果，不采集配置或输入内容，无变量|确认身份、版本、签名、唯一安装和运行状态后清理旧的本地发布产物，保留用户数据|
|PUB|git origin 与 GitHub CLI，Panghu98/VoiceInput 的 v0.1.88 标签、Release、latest 和下载回读|现有 git 和 gh 授权，需 Contents 写权限，凭据敏感，留在现有凭据存储，无新增变量|只发布标签与一个 DMG，保留历史远端版本，不推送分支，回读公开版本并校验下载哈希|
