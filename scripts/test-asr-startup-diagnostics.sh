#!/bin/bash
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
test_root=$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-asr-diagnostics.XXXXXX")
trap 'rm -rf "$test_root"' EXIT

# Compile only the source required for deterministic client-state tests. No app,
# microphone, model configuration, network connection, or production log is used.
swiftc -swift-version 5 -emit-module -emit-library -module-name VoiceInputCore \
  "$repo_root"/mac-app/Sources/VoiceInputCore/*.swift \
  -emit-module-path "$test_root/VoiceInputCore.swiftmodule" \
  -o "$test_root/libVoiceInputCore.dylib"
cat "$repo_root/mac-app/Sources/VoiceInput/SpeechPipelineClients.swift" \
  "$repo_root/scripts/test-asr-startup-diagnostics.swift" > "$test_root/ASRStartupDiagnostics.swift"
swiftc -swift-version 5 -parse-as-library -I "$test_root" -L "$test_root" -lVoiceInputCore \
  -Xlinker -rpath -Xlinker "$test_root" \
  "$repo_root/mac-app/Sources/VoiceInput/ModelConnectionValidator.swift" \
  "$test_root/ASRStartupDiagnostics.swift" -o "$test_root/asr-startup-diagnostics"
"$test_root/asr-startup-diagnostics"
