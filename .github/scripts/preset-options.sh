#!/usr/bin/env bash
# Prints ripple arguments, or nothing when every package should run.
# A push cannot use --preset ci-pr: after the push, origin/main is the
# commit just pushed, so that diff is empty. The push value is one quoted
# word because the workflow inserts it without quoting again.
set -euo pipefail

zero="0000000000000000000000000000000000000000"

case "$GITHUB_EVENT_NAME" in
  pull_request)
    printf '%s\n' '--preset ci-pr'
    ;;
  push)
    before="$(jq -r '.before // empty' "$GITHUB_EVENT_PATH")"
    if [[ -n "$before" && "$before" != "$zero" ]]; then
      printf '%s\n' "\"--changed={checks: [range:${before}..${GITHUB_SHA}], exclude: ['**/*.md']}\""
    fi
    ;;
esac
