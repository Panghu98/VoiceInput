#!/bin/zsh
set -euo pipefail
script_dir=${0:A:h}
app_dir=${script_dir:h}
motion_dir=$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-rewrite-motion.XXXXXX")
trap 'rm -rf "$motion_dir"' EXIT
swiftc -parse-as-library "$app_dir"/Sources/VoiceInputCore/*.swift "$script_dir/test-rewrite-motion.swift" -o "$motion_dir/check"
"$motion_dir/check"
