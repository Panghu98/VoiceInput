#!/bin/zsh
set -euo pipefail
APP_ROOT="${0:A:h:h}"
TEST_DIR="$(mktemp -d /tmp/voiceinput-fn-unit.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc \
  "$APP_ROOT/Sources/VoiceInputCore/ShortcutStateMachine.swift" \
  "$APP_ROOT/Sources/VoiceInputCore/FunctionKeyEdgeState.swift" \
  "$APP_ROOT/Tests/VoiceInputFnTests/main.swift" \
  -o "$TEST_DIR/VoiceInputFnTests"
"$TEST_DIR/VoiceInputFnTests"
