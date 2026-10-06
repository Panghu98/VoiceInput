#!/bin/zsh
set -euo pipefail
repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
test_work="$(mktemp -d "${TMPDIR:-/tmp}/voiceinput-sink.XXXXXX")"
trap 'rm -rf "$test_work"' EXIT
ring_root="$repo_root/mac-app/Sources/VoiceInputAudioRing"
sources="$repo_root/mac-app/Sources/VoiceInput"

cat > "$test_work/module.modulemap" <<MAP
module VoiceInputAudioRing {
    header "$ring_root/include/VoiceInputAudioRing.h"
    export *
}
MAP
clang -std=c11 -Wall -Wextra -Werror -I "$ring_root/include" -c "$ring_root/VoiceInputAudioRing.c" -o "$test_work/ring.o"
clang -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined -I "$ring_root/include" \
    "$ring_root/VoiceInputAudioRing.c" "$repo_root/mac-app/scripts/test-recorder-sink-ring.c" -o "$test_work/ring-sanitizers"
"$test_work/ring-sanitizers"
clang -std=c11 -Wall -Wextra -Werror -fsanitize=thread -I "$ring_root/include" \
    "$ring_root/VoiceInputAudioRing.c" "$repo_root/mac-app/scripts/test-recorder-sink-ring.c" -o "$test_work/ring-thread-sanitizer"
"$test_work/ring-thread-sanitizer"
swiftc -I "$test_work" "$sources/RecorderSinkBridge.swift" "$sources/RecorderPCMConverter.swift" \
    "$repo_root/mac-app/scripts/test-recorder-sink.swift" "$test_work/ring.o" -o "$test_work/sink"
"$test_work/sink"
swiftc "$sources/SerialAudioRecorderLifecycle.swift" "$repo_root/mac-app/scripts/test-audio-recorder-lifecycle.swift" -o "$test_work/lifecycle"
"$test_work/lifecycle"
swiftc "$sources/RecorderPCMConverter.swift" "$repo_root/mac-app/scripts/test-recorder-pcm-converter.swift" -o "$test_work/converter"
"$test_work/converter"
swiftc "$sources/RecorderPCMConverter.swift" "$repo_root/mac-app/scripts/test-recorder-bluetooth-format.swift" -o "$test_work/formats"
"$test_work/formats"
swiftc "$sources/SerialAudioRecorderLifecycle.swift" "$sources/RecorderCaptureState.swift" \
    "$repo_root/mac-app/scripts/test-recorder-capture-state.swift" -o "$test_work/capture-state"
"$test_work/capture-state"
