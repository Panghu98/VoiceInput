#!/bin/zsh
set -euo pipefail

EXPECTED_REPOSITORY="${1:-Panghu98/VoiceInput}"
EXPECTED_BRANCH="${2:-main}"

fail() {
  print -u2 -r -- "✗ GITHUB-SYNC $1"
  exit 1
}

command -v gh >/dev/null 2>&1 || fail "未找到 GitHub CLI"

account="$(gh api user --jq .login)"
[[ "$account" == "Panghu98" ]] || fail "当前 GitHub 账号不是 Panghu98"

repository="$(gh repo view "$EXPECTED_REPOSITORY" --json nameWithOwner --jq .nameWithOwner)"
visibility="$(gh repo view "$EXPECTED_REPOSITORY" --json visibility --jq .visibility)"
permission="$(gh repo view "$EXPECTED_REPOSITORY" --json viewerPermission --jq .viewerPermission)"
default_branch="$(gh repo view "$EXPECTED_REPOSITORY" --json defaultBranchRef --jq .defaultBranchRef.name)"

[[ "$repository" == "$EXPECTED_REPOSITORY" ]] || fail "仓库指向不匹配"
[[ "$visibility" == "PRIVATE" ]] || fail "目标仓库不是私有仓库"
[[ "$permission" == "ADMIN" ]] || fail "当前账号缺少 ADMIN 权限"
[[ "$default_branch" == "$EXPECTED_BRANCH" ]] || fail "默认分支不匹配"

current_branch="$(git branch --show-current)"
[[ "$current_branch" == "$EXPECTED_BRANCH" ]] || fail "当前分支不是 $EXPECTED_BRANCH"

local_sha="$(git rev-parse HEAD)"
tracking_sha="$(git rev-parse "origin/$EXPECTED_BRANCH")"
api_sha="$(gh api "repos/$EXPECTED_REPOSITORY/git/ref/heads/$EXPECTED_BRANCH" --jq .object.sha)"

[[ "$local_sha" == "$tracking_sha" ]] || fail "本地 HEAD 与 origin/$EXPECTED_BRANCH 不一致"
[[ "$local_sha" == "$api_sha" ]] || fail "本地 HEAD 与 GitHub API 返回的远端提交不一致"

for expected_path in README.md .gitignore mac-app/Package.swift prototype/package.json; do
  gh api "repos/$EXPECTED_REPOSITORY/contents/$expected_path?ref=$EXPECTED_BRANCH" --silent \
    || fail "远端缺少关键路径：$expected_path"
done

print -r -- "✓ GITHUB-SYNC $EXPECTED_REPOSITORY@$EXPECTED_BRANCH 已同步：${local_sha[1,12]}"
