#!/usr/bin/env bash
# Prints ripple arguments, or nothing when every package should run.
# A push cannot use --preset ci-pr: after the push, origin/main is the
# commit just pushed, so that diff is empty. The push value is one quoted
# word because the workflow inserts it without quoting again.
# A force-push can leave the previous tip unreferenced, so fetch-depth 0
# does not download it. Emit the range only when that commit is present.
set -euo pipefail

zero="0000000000000000000000000000000000000000"

commit_exists() {
  git cat-file -e "${1}^{commit}" 2>/dev/null
}

case "$GITHUB_EVENT_NAME" in
  pull_request)
    printf '%s\n' '--preset ci-pr'
    ;;
  push)
    before="$(jq -r '.before // empty' "$GITHUB_EVENT_PATH")"
    if [[ -n "$before" && "$before" != "$zero" ]]; then
      if ! commit_exists "$before"; then
        git fetch --no-tags origin "$before" || true
      fi
      if commit_exists "$before"; then
        printf '%s\n' "\"--changed={checks: [range:${before}..${GITHUB_SHA}], exclude: ['**/*.md']}\""
      fi
    fi
    ;;
esac
