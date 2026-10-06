#!/bin/zsh
# Compiles pure production timeline code; does not build or open the app.
set -euo pipefail
script_dir=${0:A:h}
app_dir=${script_dir:h}
motion_root=$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-motion.XXXXXX")
motion_tmp="$motion_root/test.noindex"
mkdir "$motion_tmp"
swiftc -parse-as-library "$app_dir"/Sources/VoiceInputCore/*.swift "$script_dir/test-recorder-motion.swift" -o "$motion_tmp/check-motion"
"$motion_tmp/check-motion"
print -r -- "Retained test binary: $motion_tmp/check-motion"
