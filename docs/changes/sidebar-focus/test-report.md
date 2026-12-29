# 「主页」常驻蓝框修复验证

**0.1.85 已安装并后台运行。** 真实后台窗口的「主页」只有灰色选中底。活动窗口的鼠标切页、键盘操作和正式「关于」页仍待验收。

2026-12-29 17:28:48 至 17:38:09（北京时间），含开发、试验、打包和复查共 9 分 21 秒。环境为 macOS 27.3（26C62）arm64、Swift 6.4.2。原截图为 macOS 26.7.3，本轮没有该系统的活动窗口。参见[测试设计与依赖](test.md)。

## 范围和证据

当前主目录的源码版本是 0.1.16，远端 main 的程序版本是 0.1.20。本次从同步后的 origin/main（efb49ed）新建独立工作树，在 0d735a0 合入已安装的 0.1.84 源码（de0f3d8）。修改前核对 mac-app 与该版本无差异，已安装主程序与其 dist 的 SHA-256 一致。原工作区的未提交修改未动。

四个主导航按钮保留原有灰色选中底、按钮语义和辅助功能选中状态。进入键盘导航时允许系统显示焦点环。主窗口收到鼠标左键按下事件时，只释放主导航已有的焦点。监听仅在本进程内生效，原样返回事件，不记录按键。设置面板、输入框、模型和系统键盘偏好未修改。

### UI1 正式安装包的主窗口

后台冷启动后只读检查了正式进程的一个主窗口。辅助功能树中只有「主页」被选中，四个按钮均未聚焦。截图只保存导航区域。窗口未激活，不能据此判断激活时的焦点显示。

![UI1 - 正式安装包后台启动后的主导航](evidence/UI1-sidebar.png)

### UI3 正式安装包的页脚

正式主窗口的版本按钮显示 0.1.85，与打包校验值一致。

![UI3 - 正式主窗口右下角的版本按钮](evidence/UI3-footer.png)

## 用例与结果

| 用例 | 输入与验收条件 | 本次结果 | 耗时与退出状态 |
| --- | --- | --- | --- |
| CORE | 运行本分支核心用例和签名策略，失败数须为零 | 打包后 594 通过、0 失败。真实钥匙串身份和签名策略通过 | 核心 1.66 秒，签名 0.06 秒，均退出 0 |
| N1 | 在禁止激活的 NSWindow 加载生产 ContentView，把响应者设为主页，发出本进程内 Tab、鼠标按下、Shift-Tab 事件，检查四项、选中页及齿轮 | 旧版有 4 个可绘制焦点环的视图。新版初始为 0，Tab 后 4，鼠标按下后 0，导航旧焦点已释放。逐页切换未残留，Shift-Tab 再次为 4，齿轮焦点保留。4 组断言通过 | 旧版编译 10.19 秒，检查 0.72 秒。新脚本最终编译 5.90 秒，执行 1.77 秒，均退出 0 |
| R1 | 稳定签名 Release，检查版本、图标、音效、签名、ZIP 与解压结果 | 0.1.85，内部构建 85。签名为 VoiceInput Local Code Signing。ZIP 仅含主程序、Info.plist、签名资源、图标和提示音 | 构建 20.35 秒，dist 0.61 秒，打包 0.11 秒，完整性 0.03 秒，解压 0.01 秒，复验 0.10 秒，均退出 0 |
| R2 | 空闲时关闭旧进程，安装同一份已验证的解压包，清理后后台重启 | 旧 PID 1296 停止，正式程序 PID 42120，启动事件为 0.1.85、85。全局热键注册成功。前台应用未变化。三处哈希一致。索引仅有正式路径 | 首次退出超时见下。重试共 2.29 秒，含停止 0.16 秒、正式包验证 0.11 秒、启动 1.77 秒。最终一致性复验 0.35 秒，签名和索引复查 0.06 秒，均退出 0 |
| UI1 | 真实窗口首次打开，点击统计、词典、历史再返回，关闭设置后检查 | 后台主页已读回并截图。完整切页和返回路径阻塞 | 窗口枚举 3.10 秒，局部截图 0.29 秒，复查 0.12 秒，退出 0。交互未执行 |
| UI2 | 活动窗口中 Tab、Shift-Tab 和空格导航，随后改用鼠标 | 阻塞。无法确认自动输入和点击不会抢占键盘或鼠标。未修改系统键盘导航设置 | 交互未执行，无退出码 |
| UI3 | 真实「关于」只显示一行版本号 0.1.85 | 正式页脚已验证。真实「关于」阻塞，自动打开不能保证不激活窗口。空数据离屏补测浅色和深色均为一行短版本 | 页脚与 UI1 共用同次取证。离屏编译 5.94 秒、运行 0.73 秒，退出 0。正式「关于」未执行 |

N1 的数量表示系统可绘制焦点环的导航控件数量，并非同时显示的蓝框数。隐藏窗口不执行正常键盘遍历，脚本显式移动第一响应者并通过模型切页。测试脚本识别本机 SwiftUI 的内部视图名称，SDK 变化时须复查。发布程序不依赖该名称。

## 发布复核

- 版本源与验证脚本期望值均取自 mac-app/Resources/Info.plist。内部构建独立核对为 85。ZIP 文件为 `VoiceInput-0.1.85-85-macOS.zip`。
- dist、ZIP 解压文件和 /Applications 主程序 SHA-256 均为 `31772a09575b0e2663e1440d7e14794670fd76e740d3b9a82cdd9800e71bd92b`。
- ZIP SHA-256 为 `9530bf9c17a296f34a8aec1b6be01a5c05021f16f9ffa770aa5339a01ffd5917`。
- 登录钥匙串现有身份可用。变量 VOICEINPUT_SIGNING_IDENTITY 仅指定签名名称。无需云端变量、账号和真实音频，没有调用模型服务。
- 安装前检查上一轮输入已结束且声流未激活。解压副本通过校验后移到正式路径。复核成功后删除经版本、签名、内容清单和哈希确认的两份 0.1.84 应用、两份相同旧 ZIP（旧 dist 与下载目录）以及安装暂存目录。个人配置导出包未动。安装前后模型配置、历史、字数和用量文件哈希未变。
- 当前 dist 的程序位于 `release.noindex/VoiceInput.app`，常用的 `dist/VoiceInput.app` 路径通过相对链接保留。Spotlight 和 LaunchServices 只返回 `/Applications/VoiceInput.app`。检查了可读的本机发布目录和工作树，废纸篓及部分系统临时目录无读取权限，无法确认其内部有无更早的副本。

## 异常及后续

- 首次 NSRunningApplication.terminate 请求后 7.12 秒旧进程仍在，停止检查退出 2，安装流程在替换前退出 1（7.37 秒）。复核可执行路径、PID、空闲与非活动状态后，向该进程发送 SIGTERM 并确认退出，再完成安装。
- 诊断用离屏试验中，第一次尝试对非可选的辅助功能方法使用可选调用，编译 5.74 秒退出 1。改正后 6.37 秒编译、1.71 秒运行，均退出 0。隐藏窗口没有提供可点按的导航辅助功能节点。早期试验触发了录音器常规退出诊断事件，没有采音。最终脚本运行用独立的 CFFIXED_USER_HOME 隔离该日志。
- 首次后台读取已得到版本和选中状态，但截图工具未初始化 AppKit，0.29 秒退出 134。初始化后禁止激活，仅按正式进程窗口和控件边界截取侧栏与版本按钮，复查两张图片无输入内容。
- 后续需在用户自行打开的声流窗口核对活动状态下的切页、键盘导航、从版本按钮进入「关于」和关闭后的返回路径。已提示用户可停在「关于」供后台读取。未推送或创建 PR。

## 复核命令

在修复工作树根目录运行。下列构建与打包命令描述本次操作顺序，实际打包在将 dist 应用移到免索引目录之前完成。

```zsh
swift run --package-path mac-app VoiceInputCoreTests
mac-app/scripts/test-signing-policy.sh
VOICEINPUT_SIGNING_IDENTITY="VoiceInput Local Code Signing" mac-app/scripts/build-app.sh
mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app
archive=mac-app/dist/VoiceInput-0.1.85-85-macOS.zip
ditto -c -k --norsrc --keepParent mac-app/dist/VoiceInput.app "$archive"
unzip -tq "$archive"
check=$(mktemp -d)
ditto -x -k "$archive" "$check"
mac-app/scripts/verify-release-app.sh "$check/VoiceInput.app"
mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app
shasum -a 256 {mac-app/dist,/Applications}/VoiceInput.app/Contents/MacOS/VoiceInput
unzip -p "$archive" VoiceInput.app/Contents/MacOS/VoiceInput | shasum -a 256
mdfind "kMDItemCFBundleIdentifier == 'com.panghu.voiceinput'"
```

N1 使用本轮构建的核心对象。原生构建后端产生弃用警告，两个目标仍构建成功，分别为 1.85 秒与 4.28 秒。

```zsh
cd mac-app
for target in VoiceInputAudioRing VoiceInputCore; do
  swift build --build-system native -c release --target "$target"
done
bin=$(swift build --build-system native -c release --show-bin-path)
qa=$(mktemp -d)
sources=(Sources/VoiceInput/*.swift)
sources=("${(@)sources:#*/VoiceInputApp.swift}")
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 -j 6 \
  -I "$bin/Modules" -Xcc -fmodule-map-file="$bin/VoiceInputAudioRing.build/module.modulemap" \
  -I Sources/VoiceInputAudioRing/include "${sources[@]}" scripts/test-sidebar-focus.swift \
  "$bin"/VoiceInputCore.build/*.swift.o "$bin"/VoiceInputAudioRing.build/*.o \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$PWD/Resources/Info.plist" \
  -o "$qa/sidebar"
CFFIXED_USER_HOME="$qa" "$qa/sidebar"
```

## UI3 补充证据

以下为测试进程内的空配置渲染，仅检查单行排版和版本来源。正式应用的配置未变。

![UI3 - 浅色离屏版本行](evidence/offscreen-about-light.png)

![UI3 - 深色离屏版本行](evidence/offscreen-about-dark.png)

本轮临时编译程序、原始局部取证副本和临时偏好目录已清理。报告中的四张 PNG 已逐张检查，可解码，无输入历史、设备标识或凭据。
