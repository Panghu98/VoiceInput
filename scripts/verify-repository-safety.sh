#!/bin/zsh
set -euo pipefail

REPO_ROOT="${0:A:h:h}"
cd "$REPO_ROOT"

fail() {
  print -u2 -r -- "✗ REPO-SAFETY $1"
  exit 1
}

protected_paths=(
  ".env.integration.local"
  "mac-app/.build"
  "mac-app/dist"
  "prototype/node_modules"
  "prototype/dist"
)

for protected_path in "${protected_paths[@]}"; do
  if git ls-files --error-unmatch "$protected_path" >/dev/null 2>&1; then
    fail "受保护路径已被 Git 跟踪：$protected_path"
  fi
  git check-ignore -q "$protected_path" || fail "受保护路径未被忽略：$protected_path"
done

if git check-ignore -q ".env.integration.example"; then
  fail "非敏感示例文件不应被忽略：.env.integration.example"
fi

secret_pattern='(sk-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|-----BEGIN (RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----|Authorization:[[:space:]]*Bearer[[:space:]]+[A-Za-z0-9._~+/=-]{20,})'
matched_files="$(git grep --cached -I -l -E "$secret_pattern" || true)"
if [[ -n "$matched_files" ]]; then
  print -u2 -r -- "✗ REPO-SAFETY Git 索引存在疑似密钥模式；仅列出文件名："
  print -u2 -r -- "$matched_files"
  exit 1
fi

print -r -- "✓ REPO-SAFETY 敏感路径均被忽略，Git 索引未命中已知密钥模式"
