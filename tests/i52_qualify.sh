#!/usr/bin/env bash
# Usage: i52_qualify.sh {bg <campaign> <pairs> | rib <campaign>}   campaign = runs/I52/<name>
set -euo pipefail
T=/opt/relion-opt-tools/testbed
unset GPU_LOCK_ALLOW_BUSY
for v in ${!RELION_@}; do unset "$v"; done
mode=$1; camp=$T/runs/I52/$2; shift 2
exec timeout --kill-after=30s 10h flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" \
    python3 -u "$(dirname "$(realpath "$0")")/i52_qualify.py" "$mode" "$camp" "$@"
