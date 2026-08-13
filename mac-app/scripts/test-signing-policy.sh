#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/signing-policy.sh"

fail() {
  echo "✗ UT-037 $1" >&2
  exit 1
}

assert_equal() {
  local expected="$1"
  local actual="$2"
  local message="$3"
  [[ "$actual" == "$expected" ]] || fail "$message：期望 $expected，实际 $actual"
}

assert_equal "adhoc" "$(voiceinput_signing_mode '-')" "ad-hoc 模式分类错误"
assert_equal "local" "$(voiceinput_signing_mode 'VoiceInput Local Code Signing')" "本地身份模式分类错误"
assert_equal "developer-id" "$(voiceinput_signing_mode 'Developer ID Application: Example (TEAMID)')" "Developer ID 模式分类错误"
assert_equal "--timestamp=none" "$(voiceinput_codesign_timestamp_argument 'adhoc')" "ad-hoc 时间戳策略错误"
assert_equal "--timestamp=none" "$(voiceinput_codesign_timestamp_argument 'local')" "本地身份时间戳策略错误"
assert_equal "--timestamp" "$(voiceinput_codesign_timestamp_argument 'developer-id')" "Developer ID 时间戳策略错误"

unset VOICEINPUT_SIGNING_IDENTITY
assert_equal \
  "VoiceInput Local Code Signing" \
  "$(voiceinput_resolve_signing_identity)" \
  "默认身份未从真实登录钥匙串解析"

VOICEINPUT_SIGNING_IDENTITY="VoiceInput Local Code Signing"
export VOICEINPUT_SIGNING_IDENTITY
assert_equal \
  "VoiceInput Local Code Signing" \
  "$(voiceinput_resolve_signing_identity)" \
  "显式有效身份解析错误"

VOICEINPUT_SIGNING_IDENTITY="VoiceInput Missing Signing Identity"
export VOICEINPUT_SIGNING_IDENTITY
if missing_output="$(voiceinput_resolve_signing_identity 2>/dev/null)"; then
  fail "不存在身份被错误接受为 $missing_output"
fi

VOICEINPUT_SIGNING_IDENTITY="-"
export VOICEINPUT_SIGNING_IDENTITY
assert_equal "-" "$(voiceinput_resolve_signing_identity)" "显式 ad-hoc 入口解析错误"

echo "✓ UT-037 签名模式、时间戳、真实钥匙串解析和失败保护通过"
