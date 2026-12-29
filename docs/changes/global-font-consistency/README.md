# 全局字体一致性修复

已安装正式0.1.34(35)。主窗口使用共享字体规则，进入或离开设置不再切换字重。

- [修复代码](/Users/panghu/.codex/worktrees/voice-input-global-font-consistency/mac-app/Sources/VoiceInput/ContentView.swift)
- [统一字体规范](/Users/panghu/.codex/worktrees/voice-input-global-font-consistency/mac-app/Sources/VoiceInput/AppTypography.swift)
- [本轮补丁](/Users/panghu/.codex/worktrees/voice-input-global-font-consistency/docs/changes/global-font-consistency/fix.patch)
- [测试报告及截图](/Users/panghu/.codex/worktrees/voice-input-global-font-consistency/docs/changes/global-font-consistency/test-report.md)
- [发布ZIP](/Users/panghu/.codex/worktrees/voice-input-global-font-consistency/mac-app/dist/VoiceInput-0.1.34-35.zip)

分支codex/fix-global-font-consistency。300核心测试、正式签名和ZIP/安装一致性，以及原生来回切换验收通过；输入浮窗与业务逻辑未修改。
