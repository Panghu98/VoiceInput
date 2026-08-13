#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
APP_ROOT="${SCRIPT_DIR:h}"
APP_PATH="$APP_ROOT/dist/VoiceInput.app"

if [[ ! -d "$APP_PATH" ]]; then
  echo "Missing app bundle: $APP_PATH" >&2
  exit 1
fi

milliseconds() {
  python3 -c 'import time; print(int(time.time() * 1000))'
}

pkill -x VoiceInput 2>/dev/null || true

for run in 1 2 3; do
  started="$(milliseconds)"
  open -na "$APP_PATH"
  while ! pgrep -x VoiceInput >/dev/null; do
    sleep 0.01
  done
  appeared="$(milliseconds)"
  elapsed=$((appeared - started))
  echo "run_${run}_process_ms=$elapsed"
  sleep 0.25
  pkill -x VoiceInput 2>/dev/null || true
  while pgrep -x VoiceInput >/dev/null; do
    sleep 0.01
  done
done

size_kb="$(du -sk "$APP_PATH" | awk '{print $1}')"
echo "bundle_size_kb=$size_kb"
