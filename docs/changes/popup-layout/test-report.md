# 录音浮窗布局与主线程验证

**0.1.86（内部构建 86）已安装并后台运行。** 隐藏的原生面板中，每 100 次合成音量更新，主线程 CPU 时间中位数下降 92.5%。正式窗口的页脚版本正确。真实录音流畅度和正式「关于」页仍待验收，保留本地分支，未推送或创建 PR。

## 范围与环境

用户已确认，卡顿发生在按语音快捷键后出现的录音、实时波形和处理浮窗。本轮优化覆盖上述浮窗及结束反馈。离屏探针从录音状态开始，未测量从按键到浮窗首次显示的延迟。北京时间 2026-12-29 17:41:47 至 17:56:48，含探索、开发、打包及复查共 15 分 1 秒。Apple M5 Pro、macOS 27.3（26C62）、arm64、Swift 6.4.2。原截图为 macOS 26.7.3。已同步 origin/main（efb49ed）并在独立工作树 codex/fix-popup-layout 快进至本机 0.1.85 源码 5d4fc60，包含上轮主页焦点修复。原工作区未提交的文件未改动。

依赖、授权与清理见[测试设计](test.md)。性能探针使用 CFFIXED_USER_HOME、独立偏好和合成音量，不注册录音键，不访问录音、云服务或真实输入目标。VOICEINPUT_SIGNING_IDENTITY 使用已有本地签名身份。未更改系统偏好或用户配置。

## P1 主线程对照

在临时源码副本给 HomeView、RecorderPanel 和 LiveWaveform 添加 body 计数，生产代码不带计数。禁用测试进程的系统监控和全局键盘监听。NSHostingView 子类统计 layout()，用 CLOCK_THREAD_CPUTIME_ID 测试主线程，包含探针自身开销。使用真实 AppKit 主循环和 328 × 120 pt 非激活 NSPanel，保持窗口隐藏。主窗口加载生产 ContentView。热身 10 次后，每轮按 20 毫秒间隔输入 100 个变化音量，重复三轮。下表取各列中位数。

| 每轮约 2 秒，预期只有波形随音量更新 | 0.1.85 | 0.1.86 |
| --- | ---: | ---: |
| 波形 body 求值 | 100 | 100 |
| 主页 body 求值 | 100 | 0 |
| RecorderPanel 整体 body 求值 | 100 | 0 |
| 主窗口布局 | 100 | 0 |
| 浮窗布局 | 26,337 | 100 |
| 主线程 CPU 毫秒 | 1,738.706 | 130.936 |

| 同一次会话的其他阶段，各测一次 | 旧版布局次数 | 新版布局次数 | 旧版 / 新版主线程 CPU 毫秒 |
| --- | ---: | ---: | ---: |
| 开始收缩，300 毫秒 | 3,077 | 21 | 295.315 / 51.574 |
| 处理中，1,000 / 1,002 毫秒 | 30,014 | 27 | 998.839 / 39.256 |
| 完成反馈，550 / 554 毫秒 | 15,503 | 26 | 549.416 / 47.356 |
| 反馈结束后空闲，400 / 404 毫秒 | 11,688 | 0 | 399.695 / 0.267 |

两版均返回 idle。处理计时分别为 1,300 与 1,302 毫秒，符合收缩和处理实际用时。该检查只注入音量和状态变化，不含转写文本持续变化、真实麦克风、网络、音效或文字写入。离屏时系统动画调度可能与上屏不同，布局次数不等同于显示帧数。数据不能推断上屏帧率、整机 CPU 使用率或用户感知卡顿下降比例。

[旧版面板计数](evidence/before.log) · [新版面板计数](evidence/after.log) · [随报告脚本复跑](evidence/repro.log)

定位时，sample 在旧版主线程采到 NSHostingView.layout 和 SwiftUI ViewGraphRootValueUpdater.render。单独换掉转写或背景仍高频布局。取消波形逐柱高度动画后，25 次输入只触发 25 次布局。收缩阶段仍有 1,548 次布局，改为按时钟计算进度后显著下降。另用隐藏的无边框 NSWindow 作交叉验证，三轮录音布局中位数 28,742 → 100，收缩阶段 3,681 → 17。该探针的处理阶段循环以单次等待为准，总时长不同，主表采用固定期限的 NSPanel 结果。

[无边框窗口旧版](evidence/baseline.log) · [无边框窗口新版](evidence/final.log)

音量现在由波形单独观察。历史柱交给 Core Animation 更新，最后一柱即时响应。处理图标最多每秒 30 次，收缩和结束反馈最多每秒 60 次，隐藏后停止。去掉全局每 100 毫秒发布一次的处理计时器，用单调时钟在需要时读取时长。未改变录音、识别和写入链路。

## 用例与结果

下表各项时间单位为秒，含并行任务，除标注阻塞和下文试验异常外，命令退出状态均为 0。

| 用例 | 输入、目标和实际结果 | 耗时 |
| --- | --- | --- |
| P1 | 同一编译参数、同一测试数据，指标见上表。复跑仍为 100 次波形更新、0 次主页求值、0 次空闲布局 | 依赖 2.24、4.25，NSPanel 旧版编译 14.77、运行 9.00，新版编译 9.99、运行 9.04。复跑含编译 20.34。无边框窗口旧版 9.41 + 12.02，新版 9.89 + 9.36 |
| P2 波形 | 原生隐藏窗口 48 × 26 pt，16 根柱。首包、20 毫秒更新、100 毫秒历史峰值、实时柱无动画、15 项上限、重置和非有限值。4 组断言连续三轮通过，纯时序 12/12 | 原生编译 0.57、执行 0.87、0.30、0.30。时序编译 4.86、执行 0.51 |
| P2 动画 | 录音 31/31，改写 19/19，真实组件浅深色共 24 张离屏渲染均为 240 × 72 px，检查取消按钮未被裁掉 | 4.88、5.06，渲染编译 6.48、执行 3.20 |
| P2 关联回归 | 音量顺序、输入早于反馈、取消路径三项静态检查通过。主页焦点在隐藏窗口通过 4 组检查，覆盖初始、Tab、鼠标切页、Shift-Tab 和设置按钮 | 静态 0.03、0.02、0.02，焦点 6.65 + 1.84 |
| P2 核心 | 打包前后各 594 项通过，0 失败 | 8.25、1.58 |
| R1 | 签名策略及稳定身份通过。Release 0.1.86、构建 86，源码、dist、ZIP 命名和解压校验一致，ZIP 只有可执行文件、plist、图标、音效、签名资源 | 签名 0.59、构建 21.35、校验 0.82、打包 0.11、完整性 0.03、解压 0.01、解压复验 0.10、发布路径复验 0.11 |
| R2 | 在旧版空闲且未激活时停止 PID 42120。用已验解压包安装，正式路径五个文件逐一匹配，清理旧版后以 NSWorkspace 后台冷启动。新 PID 57219，启动事件为 0.1.86 和 86，快捷键注册成功，前台应用未变 | 辅助编译 0.32、安装总计 2.28，含停止 0.03、验包 0.11、重启 1.92。索引 0.03，最终复查 0.22 |
| UI1 | **阻塞**。正式应用浮窗需要实际触发录音。未调用全局快捷键、开麦、向前台写入或发起识别。需在用户遇到卡顿的 Mac 上按语音快捷键，分别观察浮窗首次显示、波形跟随、停止录音、处理中和退出 | 未执行，无退出码 |
| UI2 | 已核对正式窗口的版本和主页选中底。正式「关于」页 **阻塞**。打开菜单会激活应用，不能保证后台点击安全。待用户自行打开声流的「关于」页后只读核对。活动窗口下键鼠焦点仍待验收 | 正式窗口截图编译 0.30、执行 0.76。未执行交互，无退出码 |

### UI2 正式安装的主窗口

通过 ScreenCaptureKit 只读捕获运行中正式应用 810 × 662 pt 窗口的两个局部。主窗口未激活，未向应用发送输入。这里只能判断当前外观。

![UI2 - 右下角版本按钮显示 0.1.86](evidence/UI2-footer.png)

![UI2 - 后台窗口主页选中底，无蓝框](evidence/UI2-home.png)

使用正式包 Info.plist 编译隐藏测试进程，以空数据加载 AboutView。仅一行「版本号 0.1.86」，不含构建号。编译 6.79 秒，执行 0.89 秒，均退出 0。此图仅检查排版。

![UI2 - 独立测试进程的关于组件](evidence/UI2-offscreen.png)

## 异常和清理

- 探索中首次新源码编译退出 1（1.54 秒）。移除定时器时误删相邻辅助函数，已恢复并缩小改动范围。重新编译和正式构建通过。
- 首次图层断言退出 133（编译 0.55 秒，运行 0.34 秒）。离屏图层提交事务后获取不到动画。改为在外层事务提交前检查时长和实时柱，随后三轮通过。
- 正式应用的辅助功能窗口引用返回应用对象，不能读取目标坐标。只读尝试分别耗时 0.13、0.63、0.65、0.68 秒，均退出 5。后续按进程、窗口层级和尺寸筛选，用独立窗口截图验证。首次离屏排版图为透明背景，深色下难以辨读（6.64 + 0.41 秒，退出 0），改用系统窗口背景重新渲染。保留的三张 PNG 均已解码和目检，无个人内容。
- 已核对旧版版本、签名产物主程序哈希和 ZIP 哈希，清除原安装、0.1.85 发布副本、ZIP 和解压、安装暂存目录。安装和重启前后配置、历史、每日统计与用量文件一致。LaunchServices 和 Spotlight 仅找到 /Applications/VoiceInput.app。当前 dist 保留一份 release.noindex 内的应用及相对符号链接和新版 ZIP。保留私人配置导出、源码和 Git 历史。测试副本、临时偏好、二进制和原始采样均已清理。

## 可复查命令

从本分支仓库根目录运行。基线和新版的核心及音频环形缓冲目标相同。探针只在临时副本添加计数，原始采集与复跑使用同一份 [measure.swift](probe/measure.swift)。下面的复跑脚本通过临时目录隔离两轮数据。

```zsh
for target in VoiceInputAudioRing VoiceInputCore; do
  swift build --package-path mac-app --build-system native -c release --target "$target"
done
python3 - <<'PY'
import subprocess, tempfile
for root in ("../voice-input-fix-sidebar-focus", "."):
    with tempfile.TemporaryDirectory() as scratch:
        subprocess.run(["zsh", "docs/changes/popup-layout/probe/benchmark.zsh", scratch, root], check=True)
PY
b="$PWD/mac-app/.build/arm64-apple-macosx/release"
qa=$(mktemp -d)
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 -I "$b/Modules" \
  mac-app/Sources/VoiceInput/LiveWaveform.swift mac-app/scripts/test-recorder-waveform.swift \
  "$b"/VoiceInputCore.build/*.swift.o -o "$qa/bars"
CFFIXED_USER_HOME="$qa" "$qa/bars"
swiftc -parse-as-library mac-app/Sources/VoiceInputCore/*.swift mac-app/scripts/test-waveform-display-cadence.swift -o "$qa/cadence"
"$qa/cadence"
zsh mac-app/scripts/test-recorder-motion.sh
zsh mac-app/scripts/test-rewrite-motion.sh
for check in waveform-live-response feedback-input-order input-cancellation; do
  python3 "mac-app/scripts/check-$check.py"
done
sources=(mac-app/Sources/VoiceInput/*.swift)
sources=("${(@)sources:#*/VoiceInputApp.swift}")
for check in test-sidebar-focus render-rewrite-feedback; do
  swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 -j 6 \
    -I "$b/Modules" -Xcc -fmodule-map-file="$b/VoiceInputAudioRing.build/module.modulemap" \
    -I mac-app/Sources/VoiceInputAudioRing/include "${sources[@]}" "mac-app/scripts/$check.swift" \
    "$b"/VoiceInputCore.build/*.swift.o "$b"/VoiceInputAudioRing.build/*.o \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$PWD/mac-app/Resources/Info.plist" -o "$qa/$check"
  CFFIXED_USER_HOME="$qa" "$qa/$check" "$qa/renders"
done
```

### 发布与核验记录

```zsh
mac-app/scripts/test-signing-policy.sh
swift run --package-path mac-app VoiceInputCoreTests
VOICEINPUT_SIGNING_IDENTITY="VoiceInput Local Code Signing" mac-app/scripts/build-app.sh
mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app
archive=mac-app/dist/VoiceInput-0.1.86-86-macOS.zip
ditto -c -k --norsrc --keepParent mac-app/dist/VoiceInput.app "$archive"
unzip -tq "$archive"
ditto -x -k "$archive" "$qa/check.noindex"
mac-app/scripts/verify-release-app.sh "$qa/check.noindex/VoiceInput.app"
swift run --package-path mac-app VoiceInputCoreTests
# 校验安装后的同一构建
mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app
shasum -a 256 mac-app/dist/VoiceInput.app/Contents/MacOS/VoiceInput /Applications/VoiceInput.app/Contents/MacOS/VoiceInput "$archive"
unzip -p "$archive" VoiceInput.app/Contents/MacOS/VoiceInput | shasum -a 256
mdfind "kMDItemCFBundleIdentifier == 'com.panghu.voiceinput'"
```

- 签名为 VoiceInput Local Code Signing，严格验签通过。主程序三处 SHA-256 均为 `740b609ccd66222f58369e3938513cc6ccc5923fb4c08cf31e9781a8d674befa`。
- ZIP SHA-256 为 `527a7121829ee349f9593c43d0aed0e75e8ba8ea0d255ffa6762220beb1ac168`。
