#!/bin/zsh
set -euo pipefail
script_dir=${0:A:h}
app_dir=${script_dir:h}
build_dir=$(swift build --package-path "$app_dir" -c release --show-bin-path)
render_dir=$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-usage-render.XXXXXX")
trap 'rm -rf "$render_dir"' EXIT
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 \
  -I "$build_dir/Modules" \
  "$app_dir/Sources/VoiceInput/AppTypography.swift" \
  "$app_dir/Sources/VoiceInput/DailyModelUsageView.swift" \
  "$app_dir/Sources/VoiceInput/UsageHistoryChart.swift" \
  "$app_dir/Sources/VoiceInput/ConfigurationStatusFooter.swift" \
  "$script_dir/render-model-usage.swift" \
  "$build_dir"/VoiceInputCore.build/*.swift.o -o "$render_dir/render"
"$render_dir/render" "${1:?Pass an evidence directory}"
