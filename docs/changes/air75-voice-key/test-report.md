# Air75 V3 专用语音键

2026-11-21，北京时间。Mac 上的声流 0.1.84（内部构建 84）已安装并在后台启动。录音快捷键由 Shift + Z 改为 F13，保持「按键切换」。NuPhy 的 M1 Mac 配置在 FN 0 层输出 F13。原映射为区域截图。两项设置均已回读。

| 用例 | 输入与验收条件 | 本次实际结果 | 耗时、退出状态 |
| --- | --- | --- | --- |
| K1 | USB 数据线连接 Air75 V3，打开 NuPhyIO 的 M1 Mac / FN 0，选择 F12 与 Insert 之间的物理键 | 写入 F13。重新加载官方驱动后，与写入前的 84 个键位逐键比较，仅此键变化。 | 两张截图相隔 51 秒。初次点标签被键帽图层遮挡，底层映射未变；点击该键帽后成功，回读检查退出 0 |
| S1 | 在 AppKit 的正式快捷键捕获视图分别输入 F13（带和不带 function 修饰标志）、F12、Shift + Z、裸 Z | 前四种的显示名称、键码正确，裸字母被忽略。事件仅送入测试视图。 | 编译 11.36 秒，执行 0.10 秒，退出 0 |
| S2 | 将本机快捷键设为 F13、无修饰键，后台启动已安装的发布包 | 启动日志报告版本 0.1.84、构建 84，随后成功注册全局热键。偏好回读为键码 105、F13、toggle。旧 PID 19452 已退出，新 PID 87651 来自 /Applications/VoiceInput.app。 | 安装、读回与启动共 1.65 秒，退出 0 |
| CORE | 运行当前分支的核心测试 | 594 项通过，0 项失败。 | 20.53 秒，退出 0 |
| R1 | Release 构建、稳定签名、版本元数据、ZIP 完整性、安装一致性 | dist、解压的 ZIP 和 /Applications 三方的发布验证均通过，主二进制 SHA-256 均为 afb22120ec4c4595520fae4e84cc12e4e6dff12140757c70a13823066a2954da。ZIP 文件名为 VoiceInput-0.1.84-84-macOS.zip。 | Release 42.87 秒，dist 发布验证 0.49 秒，均退出 0 |
| K2 | 在实体键盘上单按目标键两次，核对开始与结束动作 | 4 分钟内 USB 监听未收到 F13，声流也没有产生开始或结束动作。尚未确认用户是否在该时段按键，实体触发及实际录音待验收。 | 240 秒，监听超时退出 4 |
| UI | 后台读取正式安装包的实际「关于」页，核对单行短版本 | 后台读取正式进程时没有可读取的窗口。关于页单行版本待验收。 | 后台窗口检查退出 0，返回窗口数 0 |

## 实际键位

K1 写入前，F12 右侧第一颗键为区域截图。

![K1 选择的截图键](evidence/keyboard-before.png)

K1 写入后，重新连接网页驱动读取键盘，目标键为 F13，右侧 Insert 和底排 FN1 均保留。

![K1 重新读取的 F13 键位](evidence/keyboard-after.png)

## 环境与复核

macOS 27.0.1（26A434）。真实依赖、权限、测试输入及回退操作见 [测试设计](test.md)。驱动使用后台浏览器和已授权的官方站点，只连接这把 Air75 V3。无需测试账号或密钥。声流使用已有的本机签名。报告不含音频或转写内容。

在项目目录用以下命令复核核心测试、构建与 ZIP。其中 dist、解压副本和安装副本分别运行 verify-release-app.sh。

```zsh
swift run --package-path mac-app VoiceInputCoreTests
mac-app/scripts/build-app.sh
mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app
mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app
unzip -tq mac-app/dist/VoiceInput-0.1.84-84-macOS.zip
shasum -a 256 {mac-app/dist,/Applications}/VoiceInput.app/Contents/MacOS/VoiceInput
```

S1 使用实际 AppKit 视图，可用以下命令复测。测试依赖 Release 构建生成的对象文件。

```zsh
cd mac-app
build_dir=$(swift build -c release --show-bin-path)
test_dir=$(mktemp -d)
sources=(Sources/VoiceInput/*.swift)
sources=("${(@)sources:#*/VoiceInputApp.swift}")
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 \
  -I "$build_dir/Modules" -Xcc -fmodule-map-file="$build_dir/VoiceInputAudioRing.build/module.modulemap" \
  -I Sources/VoiceInputAudioRing/include "${sources[@]}" scripts/test-shortcut-capture.swift \
  "$build_dir"/VoiceInputCore.build/*.swift.o "$build_dir"/VoiceInputAudioRing.build/*.o -o "$test_dir/capture"
"$test_dir/capture"
```

安装暂存目录已移除。旧版本发布目录中的 0.1.83 应用和 ZIP 已移入废纸篓。自动安全检查拦截了递归永久删除，废纸篓中两项仍可恢复。新版发布目录和 /Applications 只保留了当前版本。恢复原键位时，在同一驱动配置中把 F13 改回 MAC PRT AREA，在声流中将快捷键改回 Shift + Z。

本轮从首次读取目标键到硬件监听结束约 9 分钟。恢复实体验证时，保持 USB 模式，单按目标键两次，间隔约 2 秒。需单独验证蓝牙时，切换后重复相同操作。检查关于页时可由用户打开后后台读取。


## 2026-11-30 远程发布前复核

用户要求推送当前安装版对应源码，并把不含个人配置的安装 ZIP 上传至 GitHub Release。本次只发布现有 0.1.84 / 84 构建，不修改功能、模型配置或本机安装。

- 环境：本机 macOS，arm64；源码基线 `7c5faa8`；发布附件 `VoiceInput-0.1.84-84-macOS.zip`。
- 运行 `swift run --package-path mac-app VoiceInputCoreTests`：594 项通过，0 项失败，退出 0；构建耗时 7.43 秒。测试含临时文件和隔离偏好存储用例，不调用真实云端模型；本轮未记录逐用例耗时。
- 对 dist 和 `/Applications` 分别运行 `mac-app/scripts/verify-release-app.sh`：版本、资源、稳定签名均通过，退出 0。`unzip -tq` 通过，退出 0；上述命令与测试顺序执行，工具未记录总耗时。
- ZIP 解压数据中的主二进制与安装副本逐字节一致；dist 与安装副本 SHA-256 均为 `afb22120ec4c4595520fae4e84cc12e4e6dff12140757c70a13823066a2954da`。
- 安装 ZIP SHA-256 为 `74f2fd68feffb1900813d301b2ffbeaf299b3021b3d4a011384624d547fd0631`。
- ZIP 严格枚举为 5 个文件：主程序、Info.plist、代码签名资源、应用图标、提示音。无模型配置、偏好备份、输入历史或日志。刚导出的私人迁移 ZIP 不在上传清单。
- 使用本机现有 API Key 在内存中匹配源码树、待推送 Git 对象和 ZIP 解压内容，覆盖原文、JSON 转义、URL 编码、Base64、UTF-16 形式，1859 个 Git 对象无匹配；密钥未写入输出或报告。
- 清理：核心测试正常退出。本轮不安装或重启应用，不修改真实配置，不创建录音。
- 未覆盖：没有重新执行云端模型调用、实体键盘触发或关于页 UI 验收；原报告 K2 与 UI 的待验收状态保持。发布说明必须披露，不能以本轮包检查代替。

- Gitleaks 8.30.1：待推送提交扫描退出 0、无发现；当前完整源码树扫描退出 1，唯一命中为 `docs/changes/sidebar-contrast/evidence/before.json:14` 中 FunctionKeyEdgeState.swift 的 SHA-256。已逐字节重算对应源文件，哈希相同，确认为校验值误报，无凭据发现。扫描报告使用 100% 脱敏并仅保留在本机临时审计目录。
