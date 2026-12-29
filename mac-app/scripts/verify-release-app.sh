#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
APP_ROOT="${SCRIPT_DIR:h}"
APP_PATH="${1:-$APP_ROOT/dist/VoiceInput.app}"
PLIST_PATH="$APP_PATH/Contents/Info.plist"
ICON_PATH="$APP_PATH/Contents/Resources/VoiceInput.icns"
SVG_PATH="$APP_ROOT/Resources/VoiceInputIcon.svg"

fail() {
  echo "✗ UI-039 $1" >&2
  exit 1
}

pass() {
  echo "✓ UI-039 $1"
}

[[ -x "$APP_PATH/Contents/MacOS/VoiceInput" ]] || fail "发布包可执行文件不存在"
[[ -x "$APP_PATH/Contents/Helpers/VoiceInputUpdater" ]] || fail "更新助手缺失"
/usr/bin/codesign --verify --strict "$APP_PATH/Contents/Helpers/VoiceInputUpdater"
[[ -f "$PLIST_PATH" ]] || fail "Info.plist 不存在"

short_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST_PATH")
bundle_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST_PATH")
multiple_instances=$(/usr/libexec/PlistBuddy -c 'Print :LSMultipleInstancesProhibited' "$PLIST_PATH" 2>/dev/null || true)
icon_file=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$PLIST_PATH" 2>/dev/null || true)

expected_short_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_ROOT/Resources/Info.plist")
expected_bundle_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_ROOT/Resources/Info.plist")
[[ "$short_version" == "$expected_short_version" ]] || fail "CFBundleShortVersionString 不是 $expected_short_version"
[[ "$bundle_version" == "$expected_bundle_version" ]] || fail "CFBundleVersion 不是 $expected_bundle_version"
[[ "${short_version##*.}" == "$bundle_version" ]] || fail "对外版本号末段与构建号不一致"
cmp -s "$APP_ROOT/Resources/Completion.wav" "$APP_PATH/Contents/Resources/Completion.wav" || fail "提示音资源缺失或与选定源文件不一致"
pass "选定轻快双音资源完整"
[[ "$multiple_instances" == "true" ]] || fail "未声明 LSMultipleInstancesProhibited=true"
[[ "$icon_file" == "VoiceInput.icns" ]] || fail "CFBundleIconFile 未指向 VoiceInput.icns"
[[ -f "$ICON_PATH" ]] || fail "发布包未携带 VoiceInput.icns"
pass "版本、单实例和图标元数据正确"

if rg -q '<(linearGradient|radialGradient)|filter=|opacity=' "$SVG_PATH"; then
  fail "图标源文件包含渐变、滤镜或透明度效果"
fi
fill_count=$(rg -o 'fill="#[0-9A-Fa-f]{6}"' "$SVG_PATH" | sort -u | wc -l | tr -d ' ')
[[ "$fill_count" == "2" ]] || fail "图标源文件不是恰好两种平面颜色"
pass "图标源文件为两色无渐变设计"

iconset_root=$(mktemp -d)
trap 'rm -rf "$iconset_root"' EXIT
iconset_dir="$iconset_root/VoiceInput.iconset"
/usr/bin/iconutil -c iconset "$ICON_PATH" -o "$iconset_dir"
for filename in icon_16x16.png icon_16x16@2x.png icon_32x32.png icon_32x32@2x.png icon_128x128.png icon_128x128@2x.png icon_256x256.png icon_256x256@2x.png icon_512x512.png icon_512x512@2x.png; do
  [[ -f "$iconset_dir/$filename" ]] || fail "图标缺少 $filename"
done
pass "VoiceInput.icns 覆盖标准 macOS 图标尺寸"

/usr/bin/codesign --verify --deep --strict "$APP_PATH"
/usr/bin/plutil -lint "$PLIST_PATH" >/dev/null
signature_info=$(/usr/bin/codesign -dv --verbose=4 "$APP_PATH" 2>&1)
designated_requirement=$(/usr/bin/codesign -dr - "$APP_PATH" 2>&1)
authority=$(echo "$signature_info" | /usr/bin/sed -n 's/^Authority=//p' | /usr/bin/head -n 1)

if echo "$signature_info" | /usr/bin/grep -q '^Signature=adhoc$'; then
  fail "正式发布包仍使用 ad-hoc 签名"
fi
[[ -n "$authority" ]] || fail "正式发布包缺少签名 Authority"
if echo "$designated_requirement" | /usr/bin/grep -q 'cdhash'; then
  fail "指定要求仍绑定单次构建 CDHash"
fi
pass "发布包由稳定身份 $authority 签名，指定要求不依赖 CDHash"
pass "发布包签名与 Info.plist 有效"
