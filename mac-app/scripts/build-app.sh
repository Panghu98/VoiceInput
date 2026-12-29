#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
APP_ROOT="${SCRIPT_DIR:h}"
DIST_DIR="$APP_ROOT/dist"
APP_DIR="$DIST_DIR/VoiceInput.app"
TEMP_APP="$DIST_DIR/.VoiceInput.app.tmp"
source "$SCRIPT_DIR/signing-policy.sh"

SIGNING_IDENTITY="$(voiceinput_resolve_signing_identity)"
SIGNING_MODE="$(voiceinput_signing_mode "$SIGNING_IDENTITY")"
TIMESTAMP_ARGUMENT="$(voiceinput_codesign_timestamp_argument "$SIGNING_MODE")"
echo "Signing mode: $SIGNING_MODE"
echo "Signing identity: $SIGNING_IDENTITY"

"$APP_ROOT/scripts/generate-app-icon.sh"
swift build --package-path "$APP_ROOT" -c release --product VoiceInput
swift build --package-path "$APP_ROOT" -c release --product VoiceInputUpdater
BIN_DIR="$(swift build --package-path "$APP_ROOT" -c release --show-bin-path)"

if [[ -e "$TEMP_APP" ]]; then
  rm -rf "$TEMP_APP"
fi
mkdir -p "$TEMP_APP/Contents/MacOS" "$TEMP_APP/Contents/Resources" "$TEMP_APP/Contents/Helpers"
/usr/bin/ditto "$BIN_DIR/VoiceInputUpdater" "$TEMP_APP/Contents/Helpers/VoiceInputUpdater"
/usr/bin/codesign --force --sign "$SIGNING_IDENTITY" "$TIMESTAMP_ARGUMENT" "$TEMP_APP/Contents/Helpers/VoiceInputUpdater"
/usr/bin/ditto "$BIN_DIR/VoiceInput" "$TEMP_APP/Contents/MacOS/VoiceInput"
/usr/bin/ditto "$APP_ROOT/Resources/Info.plist" "$TEMP_APP/Contents/Info.plist"
/usr/bin/ditto "$APP_ROOT/Resources/VoiceInput.icns" "$TEMP_APP/Contents/Resources/VoiceInput.icns"
/usr/bin/ditto "$APP_ROOT/Resources/Completion.wav" "$TEMP_APP/Contents/Resources/Completion.wav"
chmod 755 "$TEMP_APP/Contents/MacOS/VoiceInput"

/usr/bin/codesign \
  --force \
  --deep \
  --sign "$SIGNING_IDENTITY" \
  "$TIMESTAMP_ARGUMENT" \
  "$TEMP_APP"

if [[ -e "$APP_DIR" ]]; then
  rm -rf "$APP_DIR"
fi
mv "$TEMP_APP" "$APP_DIR"
/usr/bin/codesign --verify --deep --strict "$APP_DIR"
/usr/bin/plutil -lint "$APP_DIR/Contents/Info.plist"

SIZE_KB="$(du -sk "$APP_DIR" | awk '{print $1}')"
echo "Built: $APP_DIR"
echo "Bundle size: ${SIZE_KB} KB"
