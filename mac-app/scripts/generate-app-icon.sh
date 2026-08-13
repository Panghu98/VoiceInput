#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
APP_ROOT="${SCRIPT_DIR:h}"
SVG_PATH="$APP_ROOT/Resources/VoiceInputIcon.svg"
PNG_PATH="$APP_ROOT/Resources/VoiceInputIcon.png"
ICNS_PATH="$APP_ROOT/Resources/VoiceInput.icns"
ICONSET_ROOT=$(mktemp -d)
ICONSET_DIR="$ICONSET_ROOT/VoiceInput.iconset"
trap 'rm -rf "$ICONSET_ROOT"' EXIT

mkdir -p "$ICONSET_DIR"
/usr/bin/sips -s format png "$SVG_PATH" --out "$PNG_PATH" >/dev/null

make_icon() {
  local pixels="$1"
  local filename="$2"
  /usr/bin/sips -z "$pixels" "$pixels" "$PNG_PATH" --out "$ICONSET_DIR/$filename" >/dev/null
}

make_icon 16 icon_16x16.png
make_icon 32 icon_16x16@2x.png
make_icon 32 icon_32x32.png
make_icon 64 icon_32x32@2x.png
make_icon 128 icon_128x128.png
make_icon 256 icon_128x128@2x.png
make_icon 256 icon_256x256.png
make_icon 512 icon_256x256@2x.png
make_icon 512 icon_512x512.png
make_icon 1024 icon_512x512@2x.png

/usr/bin/iconutil -c icns "$ICONSET_DIR" -o "$ICNS_PATH"
echo "Generated: $PNG_PATH"
echo "Generated: $ICNS_PATH"
