#!/bin/bash
# Prints flushed coverde stage files, and samples a process that is still
# alive after the merge step should have finished.

set -u

dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
seconds="${COVERDE_STAGE_WATCH_SECONDS:-20}"
sleep "$seconds"

echo "coverde stage watch: checking ${dir}"
shopt -s nullglob
logs=("${dir}"/coverde-stage-*.log)
if [ "${#logs[@]}" -eq 0 ]; then
  echo "coverde stage watch: no stage logs"
  exit 0
fi

for log in "${logs[@]}"; do
  echo "===== ${log} ====="
  cat "${log}"
  base="$(basename "${log}")"
  pid="${base#coverde-stage-}"
  pid="${pid%.log}"
  if kill -0 "${pid}" 2>/dev/null; then
    echo "coverde stage watch: pid ${pid} still alive"
    ps -p "${pid}" -o pid,ppid,stat,command || true
    if command -v sample >/dev/null 2>&1; then
      sample_file="${dir}/coverde-sample-${pid}.txt"
      sample "${pid}" 3 -mayDie -file "${sample_file}" || true
      echo "===== sample ${pid} ====="
      if [ -f "${sample_file}" ]; then
        cat "${sample_file}"
      fi
    else
      echo "coverde stage watch: sample is not available"
    fi
    kill "${pid}" 2>/dev/null || true
    sleep 1
    kill -9 "${pid}" 2>/dev/null || true
    echo "coverde stage watch: signaled pid ${pid}"
  else
    echo "coverde stage watch: pid ${pid} has exited"
  fi
done
