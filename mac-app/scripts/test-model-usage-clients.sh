#!/bin/zsh
set -euo pipefail
script_dir=${0:A:h}
app_dir=${script_dir:h}
build_dir=$(swift build --package-path "$app_dir" -c release --show-bin-path)
probe_dir=$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-usage-clients.XXXXXX")
trap 'rm -rf "$probe_dir"' EXIT
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 \
  -I "$build_dir/Modules" \
  "$app_dir/Sources/VoiceInput/SpeechPipelineClients.swift" \
  "$app_dir/Sources/VoiceInput/ModelConnectionValidator.swift" \
  "$script_dir/test-model-usage-clients.swift" \
  "$build_dir"/VoiceInputCore.build/*.swift.o -o "$probe_dir/probe"
"$probe_dir/probe" "$@"
