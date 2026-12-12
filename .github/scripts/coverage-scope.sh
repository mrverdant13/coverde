#!/usr/bin/env bash
# Prints one ripple filter argument, or nothing when the run should cover
# every package. A push cannot use --preset ci-pr: after the push, origin/main
# is the commit just pushed, so that diff is empty.
set -euo pipefail

event="${1:-}"
before="${2:-}"
sha="${3:-}"
zero="0000000000000000000000000000000000000000"

if [[ "$event" == "pull_request" ]]; then
  printf '%s\n' '--preset=ci-pr'
elif [[ "$event" == "push" && -n "$before" && "$before" != "$zero" ]]; then
  printf '%s\n' "--changed={checks: [range:${before}..${sha}], exclude: [\"**/*.md\"]}"
fi
