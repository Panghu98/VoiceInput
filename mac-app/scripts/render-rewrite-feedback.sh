#!/bin/zsh
set -euo pipefail
script_dir=${0:A:h}
app_dir=${script_dir:h}
destination=${1:?Pass an evidence directory}
build_dir=$(swift build --package-path "$app_dir" -c release --show-bin-path)
render_dir=$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-rewrite-render.XXXXXX")
trap 'rm -rf "$render_dir"' EXIT
sources=("$app_dir"/Sources/VoiceInput/*.swift)
sources=(${sources:#*/VoiceInputApp.swift})
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 \
    -I "$build_dir/Modules" \
    -Xcc "-fmodule-map-file=$build_dir/VoiceInputAudioRing.build/module.modulemap" \
    -Xcc "-I$app_dir/Sources/VoiceInputAudioRing/include" \
    "${sources[@]}" "$script_dir/render-rewrite-feedback.swift" \
    "$build_dir"/VoiceInputCore.build/*.swift.o \
    "$build_dir"/VoiceInputAudioRing.build/*.c.o \
    -o "$render_dir/render"
"$render_dir/render" "$destination"
