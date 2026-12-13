#!/usr/bin/env bash
set -euo pipefail
r=$(cd -- "$(dirname -- "$0")" && pwd -P)
if [[ ${1:-} == --preflight && $# == 1 ]]; then
    exec flock /tmp/relion-opt-build-or-bench.lock python3 -u "$r/runner.py" --preflight
fi
[[ $# == 0 ]]
set -o noclobber
exec > "$r/launch.log" 2>&1
trap 'rc=$?; printf "%s\n" "$rc" > "$r/exit-code.txt"' EXIT
unset GPU_LOCK_ALLOW_BUSY
# Deadline includes both locks and all postprocessing. GNU timeout signals its process group.
timeout --kill-after=30s 3h flock /tmp/relion-opt-build-or-bench.lock "$r/../../gpu_lock.sh" python3 -u "$r/runner.py" --locked
