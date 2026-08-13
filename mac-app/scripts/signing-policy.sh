#!/bin/zsh

VOICEINPUT_LOCAL_SIGNING_IDENTITY_DEFAULT="VoiceInput Local Code Signing"

voiceinput_signing_mode() {
  local identity="$1"

  case "$identity" in
    "-")
      print -r -- "adhoc"
      ;;
    "Developer ID Application:"*)
      print -r -- "developer-id"
      ;;
    *)
      print -r -- "local"
      ;;
  esac
}

voiceinput_codesign_timestamp_argument() {
  local mode="$1"

  case "$mode" in
    adhoc|local)
      print -r -- "--timestamp=none"
      ;;
    developer-id)
      print -r -- "--timestamp"
      ;;
    *)
      print -u2 -r -- "未知签名模式：$mode"
      return 1
      ;;
  esac
}

voiceinput_codesign_identity_exists() {
  local identity="$1"
  local identities
  local line
  local login_keychain="$HOME/Library/Keychains/login.keychain-db"

  identities="$(/usr/bin/security find-identity -v -p codesigning "$login_keychain")" || return 1
  while IFS= read -r line; do
    if [[ "$line" == *\"${identity}\" ]]; then
      return 0
    fi
  done <<< "$identities"
  return 1
}

voiceinput_resolve_signing_identity() {
  local identity

  if (( ${+VOICEINPUT_SIGNING_IDENTITY} )); then
    identity="$VOICEINPUT_SIGNING_IDENTITY"
  else
    identity="${VOICEINPUT_LOCAL_SIGNING_IDENTITY:-$VOICEINPUT_LOCAL_SIGNING_IDENTITY_DEFAULT}"
  fi

  if [[ -z "$identity" ]]; then
    print -u2 -r -- "签名身份不能为空；设置为有效身份名称，或仅在隔离诊断时显式设置 VOICEINPUT_SIGNING_IDENTITY=-"
    return 1
  fi

  if [[ "$identity" != "-" ]] && ! voiceinput_codesign_identity_exists "$identity"; then
    print -u2 -r -- "找不到有效代码签名身份：$identity"
    print -u2 -r -- "请先创建或导入该身份；不会静默降级为 ad-hoc。"
    return 1
  fi

  print -r -- "$identity"
}
