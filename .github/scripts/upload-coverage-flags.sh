#!/usr/bin/env bash
# Uploads each coverage/flags/<package>.lcov.info under a Codecov flag named
# after that package, then sends notifications once. Codecov is configured
# with manual_trigger, so a comment posted after the first file would miss
# the rest.
set -euo pipefail

if [[ -z "${CODECOV_TOKEN:-}" ]]; then
  echo "CODECOV_TOKEN is absent; skipping upload."
  exit 0
fi

files=()
for file in coverage/flags/*.lcov.info; do
  if [[ -f "$file" ]]; then
    files+=("$file")
  fi
done
if [[ ${#files[@]} -eq 0 ]]; then
  echo "No coverage traces to upload."
  exit 0
fi

cli_dir="$(mktemp -d)"
trap 'rm -rf "$cli_dir"' EXIT
filename="codecov"
version="${CODECOV_CLI_VERSION:-latest}"
base_url="https://cli.codecov.io/${version}/linux"
curl -fsSL --retry 5 --retry-delay 2 -o "${cli_dir}/${filename}" "${base_url}/${filename}"
curl -fsSL --retry 5 --retry-delay 2 -o "${cli_dir}/${filename}.SHA256SUM" "${base_url}/${filename}.SHA256SUM"
curl -fsSL --retry 5 --retry-delay 2 -o "${cli_dir}/${filename}.SHA256SUM.sig" "${base_url}/${filename}.SHA256SUM.sig"
curl -fsSL --retry 5 --retry-delay 2 https://keybase.io/codecovsecops/pgp_keys.asc |
  gpg --batch --no-default-keyring --import
gpg --batch --verify "${cli_dir}/${filename}.SHA256SUM.sig" "${cli_dir}/${filename}.SHA256SUM"
(
  cd "$cli_dir"
  sha256sum -c "${filename}.SHA256SUM"
)
chmod +x "${cli_dir}/${filename}"

root="$(pwd)"
for file in "${files[@]}"; do
  flag="$(basename "$file" .lcov.info)"
  "${cli_dir}/${filename}" -verbose upload-coverage \
    -t "$CODECOV_TOKEN" \
    -fail-on-error \
    -disable-search \
    --file "${root}/${file}" \
    --flag "$flag"
done

"${cli_dir}/${filename}" -verbose send-notifications \
  -t "$CODECOV_TOKEN" \
  -fail-on-error
