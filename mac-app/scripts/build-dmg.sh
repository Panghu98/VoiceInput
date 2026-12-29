#!/bin/zsh
set -euo pipefail

# Usage: build-dmg.sh [VoiceInput.app] [output-directory]
dist="${0:A:h:h}/dist"
app="${1:-$dist/VoiceInput.app}"
output="${2:-$dist}"
plist="$app/Contents/Info.plist"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")
[[ "$version" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' &&
   "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" == com.panghu.voiceinput ]] ||
  { print -u2 "Invalid VoiceInput bundle or version"; exit 1; }

# Stage only the signed bundle. Never package dist or the source's parent directory.
work=$(mktemp -d "${TMPDIR:-/tmp}/VoiceInput-dmg.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/volume"
/usr/bin/ditto --norsrc --noextattr --noacl "$app" "$work/volume/VoiceInput.app"
/usr/bin/codesign --verify --deep --strict "$work/volume/VoiceInput.app"
ln -s /Applications "$work/volume/Applications"

name="VoiceInput-$version-macOS.dmg"
/usr/bin/hdiutil create -quiet -volname VoiceInput -fs HFS+ -format UDZO \
  -srcfolder "$work/volume" "$work/$name"
/usr/bin/hdiutil verify -quiet "$work/$name"
mkdir -p "$output"
mv -f "$work/$name" "$output/$name"
print -r -- "$output/$name"
