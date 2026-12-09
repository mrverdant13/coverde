#!/usr/bin/env bash
# Install this repo with `dart install` and require the verbose scope lines.
#
# Usage: check_dart_install_scope.sh local|git|hosted
#
# Git uses a bare repo created here. The ref contains a slash so Dart 3.10
# and 3.11 keep that ref as several directory segments.
# Hosted installs the coverde package published on pub.dev.
set -euo pipefail

source_kind="${1:?usage: check_dart_install_scope.sh local|git|hosted}"
repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
work="$(mktemp -d)"
# Keep the install out of the real Dart data home.
if command -v cygpath >/dev/null 2>&1; then
  export DART_DATA_HOME="$(cygpath -w "$work/home")"
else
  export DART_DATA_HOME="$work/home"
fi

version="$(
  awk '/^version:/ { print $2; exit }' \
    "$repo_root/packages/coverde_cli/pubspec.yaml"
)"
install_log="$work/install.log"

case "$source_kind" in
  local)
    dart install "$repo_root/packages/coverde_cli" | tee "$install_log"
    ;;
  git)
    if [[ "$(git -C "$repo_root" rev-parse --is-shallow-repository)" == true ]]; then
      git -C "$repo_root" fetch --unshallow origin
    fi
    bare="$work/coverde.git"
    git init --bare "$bare"
    git -C "$repo_root" push "$bare" HEAD:refs/heads/e2e/dart-install
    dart install "$bare" \
      --git-path packages/coverde_cli \
      --git-ref e2e/dart-install | tee "$install_log"
    ;;
  hosted)
    dart install coverde | tee "$install_log"
    ;;
  *)
    echo "unknown source: $source_kind" >&2
    exit 2
    ;;
esac

installed="$(
  grep '^Installed:' "$install_log" | tail -n 1 | sed 's|^Installed: ||' || true
)"
if [[ -z "$installed" ]]; then
  echo "dart install did not report an Installed: path" >&2
  exit 1
fi
if command -v cygpath >/dev/null 2>&1; then
  installed="$(cygpath -u "$installed")"
fi

absent="$work/absent"
bin_dir="$(dirname -- "$installed")"
launcher_file="${installed##*/}"

require() {
  if ! printf '%s\n' "$output" | grep -F -x -q -- "$1"; then
    echo "missing line: $1" >&2
    exit 1
  fi
}

check_invocation() {
  if ! output="$("$@" --verbose --no-update-check rm "$absent" 2>&1)"; then
    printf '%s\n' "$output"
    exit 1
  fi
  output="${output//$'\r'/}"
  printf '%s\n' "$output"
  require "executionScope: dart-install"
  require "name: coverde"
  case "$source_kind" in
    local)
      require "version: $version"
      require "source: local"
      require "relative: false"
      ;;
    git)
      require "version: $version"
      require "source: git"
      require "path: packages/coverde_cli"
      require "ref: e2e/dart-install"
      require "resolved-ref: $(git -C "$repo_root" rev-parse HEAD)"
      ;;
    hosted)
      require "source: hosted"
      require "url: https://pub.dev"
      hosted_version="$(_hosted_version)" || exit 1
      require "version: $hosted_version"
      ;;
  esac
}

# The published version lives in the bundle path, not in this checkout.
_hosted_version() {
  local resolved normalized version
  resolved="$(
    printf '%s\n' "$output" | grep -F 'resolvedExecutable: ' | head -n 1 || true
  )"
  normalized="${resolved//\\//}"
  version="$(
    printf '%s\n' "$normalized" |
      sed -n 's|.*/hosted/\([^/]*\)/bundle/bin/.*|\1|p'
  )"
  if [[ -z "$version" ]]; then
    echo "resolved executable has no hosted version: $resolved" >&2
    return 1
  fi
  printf '%s\n' "$version"
}

check_invocation "$installed"
PATH="$bin_dir:$PATH" check_invocation "$launcher_file"
(cd "$bin_dir" && check_invocation "./$launcher_file")
