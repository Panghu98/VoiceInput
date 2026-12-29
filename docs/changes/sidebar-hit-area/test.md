# 验证

依赖：SwiftUI/AppKit，正式 /Applications/VoiceInput.app，无额外账号；仅后台读取可直接执行，无法确认后台点击时记阻塞。

- BUILD-01：Release 编译。
- UI-HIT-01：主页与统计行的右侧空白、上下留白、图标、文字均可切换；设置侧栏同理。实际点击只能在已确认后台能力时执行。
- REL-01：跟随 manual-model-entry 变更的 0.1.72 (72) 完成正式签名、打包、安装、重启与一致性验证。
