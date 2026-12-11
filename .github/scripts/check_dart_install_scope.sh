#!/usr/bin/env bash
# Install this repo and require the verbose scope lines.
#
# Usage: check_dart_install_scope.sh install|dart-pub-global-activate|both source
#
# Git uses a bare repo created here. The ref contains a slash so Dart 3.10
# and 3.11 keep that ref as several directory segments for dart install.
# That bare repo is one commit deep. The checkout does not need full history.
# Hosted installs coverde from pub.dev. An empty COVERDE_HOSTED_VERSION
# installs the latest stable package. A set version installs that exact
# package, including a dev pre-release, and reads the package tree from
# COVERDE_SOURCE_ROOT.
# Pub global path is checked on Dart 3.10, which still snapshots that source.
#
# Optional environment:
#   COVERDE_HOSTED_VERSION           exact pub version for hosted installs
#   COVERDE_SOURCE_ROOT              package tree for that version
#   COVERDE_OVERRIDE_DART_DATA_HOME  plant a decoy at the default data home,
#                                    then install under a custom DART_DATA_HOME
#   COVERDE_OVERRIDE_PUB_CACHE       plant a decoy at the default pub cache,
#                                    then activate under a custom PUB_CACHE
#   COVERDE_COPY_DEST                copy the native bundle executable to
#                                    $work/<dest> and require an unknown scope
# A non-empty override or copy value selects that behavior. The value is not
# the filesystem path. COVERDE_SOURCE_ROOT is the filesystem path.
set -euo pipefail

activator="${1:?usage: check_dart_install_scope.sh install|dart-pub-global-activate|both source}"
source_kind="${2:?usage: check_dart_install_scope.sh install|dart-pub-global-activate|both source}"
override_data_home="${COVERDE_OVERRIDE_DART_DATA_HOME:-}"
override_pub_cache="${COVERDE_OVERRIDE_PUB_CACHE:-}"
copy_dest="${COVERDE_COPY_DEST:-}"
if [[ -n "$copy_dest" && ! "$copy_dest" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "copy destination must be one path segment: $copy_dest" >&2
  exit 2
fi
repo_root="$(cd "$(dirname "$0")/../.." && pwd)"

# Empty means the latest stable package. Kept separate from the version
# read back out of the command log. A constraint such as "any" or "^0.5.0"
# would install a different package than the one named here.
hosted_package_version="${COVERDE_HOSTED_VERSION:-}"
if [[ -n "$hosted_package_version" ]]; then
  if [[ ! "$hosted_package_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?(\+[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$ ]]; then
    echo "version must be an exact pub version, got: $hosted_package_version" >&2
    exit 2
  fi
  if [[ -z "${COVERDE_SOURCE_ROOT:-}" ]]; then
    echo "version requires the release tag checkout" >&2
    exit 2
  fi
  if [[ ! -d "$COVERDE_SOURCE_ROOT" ]]; then
    echo "release tag checkout is missing: $COVERDE_SOURCE_ROOT" >&2
    exit 2
  fi
  repo_root="$(cd "$COVERDE_SOURCE_ROOT" && pwd)"
  package_version="$(
    awk '/^version:/ { print $2; exit }' \
      "$repo_root/packages/coverde_cli/pubspec.yaml"
  )"
  if [[ "$package_version" != "$hosted_package_version" ]]; then
    echo "release checkout version is ${package_version:-<missing>}, expected $hosted_package_version" >&2
    exit 2
  fi
fi
if [[ "$activator" == both || "$source_kind" == hosted ]]; then
  if [[ -n "$hosted_package_version" ]]; then
    echo "hosted package version: $hosted_package_version"
  else
    echo "hosted package version: latest stable"
  fi
fi
work="$(mktemp -d)"
# A lock `dart installed` would reject. The version cannot collide with a
# real coverde release, so a log of it means the default root won.
decoy_version="0.0.0-decoy"

write_decoy_lock() {
  local lock="$1"
  mkdir -p "$(dirname "$lock")"
  cat > "$lock" <<EOF
packages:
  coverde:
    dependency: "direct main"
    description:
      url: "https://pub.dev"
    source: hosted
    version: "$decoy_version"
EOF
}

default_data_home() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -u "$LOCALAPPDATA/Dart"
    return
  fi
  if [[ -n "${XDG_STATE_HOME:-}" ]]; then
    printf '%s\n' "$XDG_STATE_HOME/Dart"
    return
  fi
  printf '%s\n' "$HOME/.local/state/Dart"
}

default_pub_cache() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -u "$LOCALAPPDATA/Pub/Cache"
    return
  fi
  printf '%s\n' "$HOME/.pub-cache"
}

plant_install_decoy() {
  local root
  root="$(default_data_home)/install/app-bundles/coverde/hosted/$decoy_version"
  mkdir -p "$root/bundle/bin"
  write_decoy_lock "$root/pubspec.lock"
}

plant_pub_cache_decoy() {
  local root
  root="$(default_pub_cache)/global_packages/coverde"
  write_decoy_lock "$root/pubspec.lock"
}

# Point the default data home and pub cache at this job's temp directory.
# The decoy still sits where a resolver that ignored the override would look,
# and the caller's real activation lock is left alone.
isolate_default_roots() {
  local home="$work/default-home"
  mkdir -p "$home"
  if command -v cygpath >/dev/null 2>&1; then
    export HOME="$(cygpath -w "$home")"
    export LOCALAPPDATA="$(cygpath -w "$home")"
  else
    export HOME="$home"
    export XDG_STATE_HOME="$home"
  fi
}

# Keep the install out of the real Dart data home.
# A decoy is planted at the default root before this override is exported.
if [[ -n "$override_data_home" || -n "$override_pub_cache" ]]; then
  isolate_default_roots
fi
if [[ -n "$override_data_home" ]]; then
  plant_install_decoy
fi
if [[ -n "$override_pub_cache" ]]; then
  plant_pub_cache_decoy
fi
if command -v cygpath >/dev/null 2>&1; then
  DART_DATA_HOME="$(cygpath -w "$work/home")"
  export DART_DATA_HOME
else
  export DART_DATA_HOME="$work/home"
fi

version="$(
  awk '/^version:/ { print $2; exit }' \
    "$repo_root/packages/coverde_cli/pubspec.yaml"
)"
install_log="$work/install.log"
pub_cache="$work/pub-cache"

prepare_git_repo() {
  local ref="$1"
  bare="$work/coverde.git"
  # A push from a depth-1 checkout is rejected. A local path clone ignores
  # --depth, so the file URL is what keeps this fixture to one commit.
  git clone --bare --depth 1 "file://${repo_root}" "$bare"
  git -C "$bare" update-ref "refs/heads/$ref" HEAD
}

case "$activator" in
  install)
    case "$source_kind" in
      local)
        dart install "$repo_root/packages/coverde_cli" | tee "$install_log"
        ;;
      git)
        prepare_git_repo e2e/dart-install
        dart install "$bare" \
          --git-path packages/coverde_cli \
          --git-ref e2e/dart-install | tee "$install_log"
        ;;
      hosted)
        if [[ -n "$hosted_package_version" ]]; then
          dart install "coverde@${hosted_package_version}" | tee "$install_log"
        else
          dart install coverde | tee "$install_log"
        fi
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
    bin_dir="$(dirname -- "$installed")"
    launcher_file="${installed##*/}"
    ;;
  dart-pub-global-activate)
    if command -v cygpath >/dev/null 2>&1; then
      PUB_CACHE="$(cygpath -w "$pub_cache")"
      export PUB_CACHE
      launcher_file="coverde.bat"
    else
      export PUB_CACHE="$pub_cache"
      launcher_file="coverde"
    fi
    case "$source_kind" in
      git)
        prepare_git_repo e2e/pub-global
        # Pub checks the commit out. Windows rejects the long fixture paths
        # unless git is allowed to use paths past MAX_PATH.
        if command -v cygpath >/dev/null 2>&1; then
          export GIT_CONFIG_COUNT=1
          export GIT_CONFIG_KEY_0=core.longpaths
          export GIT_CONFIG_VALUE_0=true
        fi
        dart pub global activate --source git "$bare" \
          --git-path packages/coverde_cli \
          --git-ref e2e/pub-global | tee "$install_log"
        ;;
      hosted)
        if [[ -n "$hosted_package_version" ]]; then
          dart pub global activate coverde "$hosted_package_version" | tee "$install_log"
        else
          dart pub global activate coverde | tee "$install_log"
        fi
        ;;
      path)
        # This SDK still snapshots a path activation. The dev dependencies
        # do not solve on it, and the executable does not use them.
        pubspec="$repo_root/packages/coverde_cli/pubspec.yaml"
        awk '
          /^dev_dependencies:/ { skip = 1; next }
          skip && /^[^[:space:]]/ { skip = 0 }
          !skip { print }
        ' "$pubspec" > "$pubspec.no-dev"
        mv "$pubspec.no-dev" "$pubspec"
        rm -f "$repo_root/packages/coverde_cli/pubspec.lock"
        dart pub global activate --source path \
          "$repo_root/packages/coverde_cli" | tee "$install_log"
        ;;
      *)
        echo "unknown dart-pub-global-activate source: $source_kind" >&2
        exit 2
        ;;
    esac
    bin_dir="$pub_cache/bin"
    installed="$bin_dir/$launcher_file"
    if [[ ! -e "$installed" ]]; then
      echo "pub global did not install $installed" >&2
      exit 1
    fi
    ;;
  both)
    dart install "$repo_root/packages/coverde_cli" | tee "$install_log"
    install_launcher="$(
      grep '^Installed:' "$install_log" | tail -n 1 | sed 's|^Installed: ||' || true
    )"
    if [[ -z "$install_launcher" ]]; then
      echo "dart install did not report an Installed: path" >&2
      exit 1
    fi
    if command -v cygpath >/dev/null 2>&1; then
      install_launcher="$(cygpath -u "$install_launcher")"
      PUB_CACHE="$(cygpath -w "$pub_cache")"
      export PUB_CACHE
      launcher_file="coverde.bat"
    else
      export PUB_CACHE="$pub_cache"
      launcher_file="coverde"
    fi
    if [[ -n "$hosted_package_version" ]]; then
      dart pub global activate coverde "$hosted_package_version" | tee "$install_log"
    else
      dart pub global activate coverde | tee "$install_log"
    fi
    pub_launcher="$pub_cache/bin/$launcher_file"
    if [[ ! -e "$pub_launcher" ]]; then
      echo "pub global did not install $pub_launcher" >&2
      exit 1
    fi
    ;;
  *)
    echo "unknown activator: $activator" >&2
    exit 2
    ;;
esac

absent="$work/absent"

require() {
  if ! printf '%s\n' "$output" | grep -F -x -q -- "$1"; then
    echo "missing line: $1" >&2
    exit 1
  fi
}

require_package_path() {
  local expected actual norm_actual norm_expected
  expected="$repo_root/packages/coverde_cli"
  if command -v cygpath >/dev/null 2>&1; then
    expected="$(cygpath -w "$expected")"
  fi
  actual="$(
    printf '%s\n' "$output" | grep -F 'path: ' | head -n 1 || true
  )"
  actual="${actual#path: }"
  norm_actual="${actual//\\//}"
  norm_expected="${expected//\\//}"
  norm_actual="${norm_actual%/}"
  norm_expected="${norm_expected%/}"
  if command -v cygpath >/dev/null 2>&1; then
    norm_actual="${norm_actual,,}"
    norm_expected="${norm_expected,,}"
  fi
  if [[ "$norm_actual" != "$norm_expected" ]]; then
    echo "path mismatch: [$actual] expected [$expected]" >&2
    exit 1
  fi
}

check_invocation() {
  # COVERDE_VERBOSE keeps `--verbose` off the command line. The Windows
  # launcher forwards those arguments to `pub global run` until a snapshot
  # exists, and pub then prints a log line that fails the job.
  if ! output="$(COVERDE_VERBOSE=true "$@" --no-update-check rm "$absent" 2>&1)"; then
    printf '%s\n' "$output"
    exit 1
  fi
  output="${output//$'\r'/}"
  printf '%s\n' "$output"
  if [[ "$activator" == dart-pub-global-activate && "$source_kind" == path ]]; then
    require "executionScope: unknown"
    if printf '%s\n' "$output" | grep -F -x -q -- \
      'executionScope: dart-pub-global-activate'; then
      echo "a path activation was labeled pub global" >&2
      exit 1
    fi
    return
  fi
  require "name: coverde"
  if [[ -n "$override_data_home" || -n "$override_pub_cache" ]] && \
    printf '%s\n' "$output" | grep -F -x -q "version: $decoy_version"; then
    echo "decoy version was reported" >&2
    exit 1
  fi
  case "$activator" in
    install)
      require "executionScope: dart-install"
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
      ;;
    dart-pub-global-activate)
      require "executionScope: dart-pub-global-activate"
      case "$source_kind" in
        git)
          require "version: $version"
          require "source: git"
          require "path: packages/coverde_cli"
          require "ref: e2e/pub-global"
          require "resolved-ref: $(git -C "$repo_root" rev-parse HEAD)"
          if printf '%s\n' "$output" | grep -E -q '^url:'; then
            echo "git log included a url line" >&2
            exit 1
          fi
          ;;
        hosted)
          require "source: hosted"
          require "url: https://pub.dev"
          hosted_version="$(_hosted_lock_version)" || exit 1
          require "version: $hosted_version"
          ;;
      esac
      ;;
  esac
}

# The copied file is the bundle executable, outside the install root.
# Its sibling lib directory is copied so a Linux runtime image can start.
copy_native_executable() {
  local source="$installed" dest_root="$work/$copy_dest" dest_dir src_lib
  dest_dir="$dest_root/bin"
  mkdir -p "$dest_dir"
  if command -v cygpath >/dev/null 2>&1; then
    source="$(
      grep -o '"[^"]*\.exe"' "$installed" | head -n 1 | tr -d '"'
    )"
    if [[ -z "$source" ]]; then
      echo "install stub has no exe path: $installed" >&2
      exit 1
    fi
    cp "$source" "$dest_dir/coverde.exe"
    copied="$dest_dir/coverde.exe"
  else
    if [[ -L "$installed" ]]; then
      source="$(readlink -f "$installed")"
    fi
    cp -L "$source" "$dest_dir/coverde"
    chmod +x "$dest_dir/coverde"
    copied="$dest_dir/coverde"
  fi
  src_lib="$(dirname "$(dirname "$source")")/lib"
  if [[ -d "$src_lib" ]]; then
    cp -a "$src_lib" "$dest_root/lib"
  fi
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

# Pub global keeps the hosted version in the activated lockfile.
_hosted_lock_version() {
  local lock version
  lock="$pub_cache/global_packages/coverde/pubspec.lock"
  if [[ ! -f "$lock" ]]; then
    echo "activated lock is missing: $lock" >&2
    return 1
  fi
  version="$(
    awk '
      /^  coverde:$/ { found = 1; next }
      found && /^  [^ ]/ { exit }
      found && /^    version: / {
        print $2
        exit
      }
    ' "$lock" | tr -d '"'
  )"
  if [[ -z "$version" ]]; then
    echo "activated lock has no coverde version" >&2
    return 1
  fi
  printf '%s\n' "$version"
}

if [[ "$activator" == both ]]; then
  activator=install
  source_kind=local
  installed="$install_launcher"
  bin_dir="$(dirname -- "$installed")"
  launcher_file="${installed##*/}"
  check_invocation "$installed"
  activator=dart-pub-global-activate
  source_kind=hosted
  installed="$pub_launcher"
  bin_dir="$(dirname -- "$installed")"
  launcher_file="${installed##*/}"
  check_invocation "$installed"
  exit 0
fi

check_invocation "$installed"
PATH="$bin_dir:$PATH" check_invocation "$launcher_file"
(cd "$bin_dir" && check_invocation "./$launcher_file")

if [[ -n "$copy_dest" ]]; then
  copy_native_executable
  activator=install
  if ! output="$(
    COVERDE_VERBOSE=true "$copied" --no-update-check rm "$absent" 2>&1
  )"; then
    printf '%s\n' "$output"
    exit 1
  fi
  output="${output//$'\r'/}"
  printf '%s\n' "$output"
  require "executionScope: unknown"
  if printf '%s\n' "$output" | grep -F -x -q -- \
    'executionScope: dart-install'; then
    echo "relocated executable kept the dart install scope" >&2
    exit 1
  fi
fi
