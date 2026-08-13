#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
APP_ROOT="${SCRIPT_DIR:h}"
APP_PATH="${1:-$APP_ROOT/dist/VoiceInput.app}"
TARGET_BUNDLE_ID="${2:-com.apple.TextEdit}"
DELAY_MILLISECONDS="${3:-4000}"
EXECUTABLE_PATH="$APP_PATH/Contents/MacOS/VoiceInput"

if [[ ! -x "$EXECUTABLE_PATH" ]]; then
  echo "模拟输入失败：找不到可执行 App：$APP_PATH" >&2
  exit 1
fi

if pgrep -f '/VoiceInput.app/Contents/MacOS/VoiceInput' >/dev/null 2>&1; then
  echo "模拟输入失败：请先退出正在运行的 VoiceInput，避免 QA 实例与正式实例冲突" >&2
  exit 1
fi

QA_DEFAULTS_SUITE="VoiceInputQA.SimulatedInput.$(/usr/bin/uuidgen)"
QA_TEMPORARY_ROOT=$(/usr/bin/mktemp -d /tmp/VoiceInputQA.SimulatedInput.XXXXXX)
QA_HISTORY_FILE="$QA_TEMPORARY_ROOT/input-history.json"
QA_MODEL_CONFIGURATION_FILE="$QA_TEMPORARY_ROOT/model-config.json"
/usr/bin/open -n "$APP_PATH" --args \
  --qa-defaults-suite "$QA_DEFAULTS_SUITE" \
  --qa-history-file "$QA_HISTORY_FILE" \
  --qa-model-config "$QA_MODEL_CONFIGURATION_FILE" \
  --qa-simulated-input "自动化模拟输入验收" \
  --qa-target-bundle-id "$TARGET_BUNDLE_ID" \
  --qa-simulation-delay-ms "$DELAY_MILLISECONDS"

QA_PROCESS_ID=""
for attempt in {1..30}; do
  QA_PROCESS_ID=$(pgrep -f -- "$QA_DEFAULTS_SUITE" | head -n 1 || true)
  [[ -n "$QA_PROCESS_ID" ]] && break
  sleep 0.1
done
if [[ -z "$QA_PROCESS_ID" ]]; then
  echo "模拟输入失败：LaunchServices 未启动 QA 实例" >&2
  exit 1
fi
echo "模拟输入已启动：pid=$QA_PROCESS_ID target=$TARGET_BUNDLE_ID delay_ms=$DELAY_MILLISECONDS cleanup=$QA_TEMPORARY_ROOT"
