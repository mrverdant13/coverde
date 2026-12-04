#!/bin/bash
# Prints flushed coverde stage files, and samples a process that is still
# alive after the merge step should have finished.

set -u

dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
seconds="${COVERDE_STAGE_WATCH_SECONDS:-20}"
sleep "$seconds"

sample_pid() {
  local pid="$1"
  echo "coverde stage watch: sampling pid ${pid}"
  ps -p "${pid}" -o pid,ppid,stat,command || true
  if command -v sample >/dev/null 2>&1; then
    local sample_file="${dir}/coverde-sample-${pid}.txt"
    sample "${pid}" 3 -mayDie -file "${sample_file}" || true
    echo "===== sample ${pid} ====="
    if [ -f "${sample_file}" ]; then
      cat "${sample_file}"
    fi
  else
    echo "coverde stage watch: sample is not available"
  fi
}

signal_pid() {
  local pid="$1"
  kill "${pid}" 2>/dev/null || true
  sleep 1
  kill -9 "${pid}" 2>/dev/null || true
  echo "coverde stage watch: signaled pid ${pid}"
}

echo "coverde stage watch: checking ${dir}"
shopt -s nullglob
logs=("${dir}"/coverde-stage-*.log)
if [ "${#logs[@]}" -eq 0 ]; then
  echo "coverde stage watch: no stage logs"
fi

waits=("${dir}"/ripple-wait-*.log)
if [ "${#waits[@]}" -eq 0 ]; then
  echo "coverde stage watch: no wait logs"
fi
for log in "${waits[@]}"; do
  echo "===== ${log} ====="
  cat "${log}"
done

for log in "${logs[@]}"; do
  echo "===== ${log} ====="
  cat "${log}"
  base="$(basename "${log}")"
  pid="${base#coverde-stage-}"
  pid="${pid%.log}"
  if kill -0 "${pid}" 2>/dev/null; then
    echo "coverde stage watch: pid ${pid} still alive"
    sample_pid "${pid}"
    signal_pid "${pid}"
  else
    echo "coverde stage watch: pid ${pid} has exited"
  fi
done

echo "coverde stage watch: looking for ripple"
found=()
while IFS= read -r line; do
  # pid= is padded with leading spaces. read drops them.
  read -r pid rest <<< "${line}"
  case "${pid}" in
    ''|*[!0-9]*)
      continue
      ;;
  esac
  case "${rest}" in
    *ripple*)
      found+=("${pid}")
      ;;
  esac
done < <(ps -ax -o pid=,command=)

if [ "${#found[@]}" -eq 0 ]; then
  echo "coverde stage watch: no ripple process"
  exit 0
fi

# Prints processes started by [parent], and their children, up to 4 levels.
child_lines=0
print_children() {
  local parent="$1"
  local depth="$2"
  if [ "${depth}" -gt 4 ]; then
    return
  fi
  while IFS= read -r line; do
    read -r child ppid stat rest <<< "${line}"
    case "${child}" in
      ''|*[!0-9]*)
        continue
        ;;
    esac
    if [ "${ppid}" = "${parent}" ]; then
      child_lines=$((child_lines + 1))
      echo "coverde stage watch: child ${child} parent ${parent} ${stat} ${rest}"
      print_children "${child}" "$((depth + 1))"
    fi
  done < <(ps -ax -o pid=,ppid=,stat=,command=)
}

for pid in "${found[@]}"; do
  child_lines=0
  echo "coverde stage watch: children of ${pid}"
  print_children "${pid}" 0
  if [ "${child_lines}" -eq 0 ]; then
    echo "coverde stage watch: pid ${pid} has no child"
  fi
  sample_pid "${pid}"
done
for pid in "${found[@]}"; do
  signal_pid "${pid}"
done
