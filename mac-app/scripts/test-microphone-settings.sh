#!/bin/zsh
set -euo pipefail
app_root="${0:A:h:h}"
test_dir=$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-microphone-settings.XXXXXX")
trap 'rm -rf "$test_dir"' EXIT
swiftc -emit-library -emit-module -module-name VoiceInputCore \
  "$app_root/Sources/VoiceInputCore/MicrophoneSelection.swift" \
  -emit-module-path "$test_dir/VoiceInputCore.swiftmodule" -o "$test_dir/libVoiceInputCore.dylib"
swiftc -I "$test_dir" -L "$test_dir" -lVoiceInputCore -Xlinker -rpath -Xlinker "$test_dir" \
  "$app_root/Sources/VoiceInput/MicrophoneDevices.swift" \
  "$app_root/Sources/VoiceInput/MicrophoneSettingsModel.swift" \
  "$app_root/Sources/VoiceInput/HostedWindowCloseObserver.swift" \
  "$app_root/scripts/test-microphone-settings.swift" -o "$test_dir/check"
"$test_dir/check"
