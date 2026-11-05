#!/bin/zsh
set -euo pipefail
app_root="${0:A:h:h}"
home_view="$app_root/Sources/VoiceInput/HomeView.swift"
settings_view="$app_root/Sources/VoiceInput/SettingsView.swift"
history_view="$app_root/Sources/VoiceInput/HistoryView.swift"
! grep -q '决定下一次语音输入' "$home_view"
grep -q 'pickerStyle(.segmented)' "$home_view"
! grep -q 'pageDescription' "$settings_view"
grep -q 'toggleStyle(SettingsSwitchStyle())' "$settings_view"
grep -q '波形灵敏度' "$settings_view"
grep -q 'model.microphonePermissionDetail' "$settings_view"
grep -q 'model.accessibilityPermissionDetail' "$settings_view"
grep -q '两阶段独立保存；验证不自动保存。' "$settings_view"
grep -q '历史保存已关闭，最近结果仅本次会话可见' "$history_view"
grep -q 'historyRetention' "$history_view"
echo 'UT-1 文案与结构约束通过（不替代真实 UI 验证）'
