#!/bin/zsh
set -euo pipefail
app_root="${0:A:h:h}"
build_dir=$(swift build --package-path "$app_root" -c release --show-bin-path)
render_dir=$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-workbench-render.XXXXXX")
trap 'rm -rf "$render_dir"' EXIT
sources=("$app_root"/Sources/VoiceInput/*.swift)
sources=("${(@)sources:#*/VoiceInputApp.swift}")
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 \
  -I "$build_dir/Modules" \
  -Xcc -fmodule-map-file="$build_dir/VoiceInputAudioRing.build/module.modulemap" \
  -I "$app_root/Sources/VoiceInputAudioRing/include" \
  "${sources[@]}" "$app_root/scripts/render-compact-workbench.swift" \
  "$build_dir"/VoiceInputCore.build/*.swift.o "$build_dir"/VoiceInputAudioRing.build/*.o \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$app_root/Resources/Info.plist" \
  -o "$render_dir/render"
"$render_dir/render" "${1:?Pass an evidence directory}"
