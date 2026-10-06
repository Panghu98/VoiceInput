#!/bin/bash
set -euo pipefail
repo_root=$(cd "$(dirname "$0")/.." && pwd)
test_root=$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-doubao-send.XXXXXX")
trap 'rm -rf "$test_root"' EXIT
swiftc -swift-version 5 -parse-as-library \
  "$repo_root/mac-app/Sources/VoiceInputCore/DoubaoRealtimeASRProtocol.swift" \
  "$repo_root/scripts/test-doubao-immediate-send.swift" \
  -o "$test_root/doubao-immediate-send"
"$test_root/doubao-immediate-send"
