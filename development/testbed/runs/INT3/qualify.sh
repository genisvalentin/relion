#!/usr/bin/env bash
# Usage: qualify.sh <campaign-name> <pairs>
set -euo pipefail
T=/opt/relion-opt-tools/testbed
unset GPU_LOCK_ALLOW_BUSY
exec timeout --kill-after=30s 6h flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" python3 -u "$T/runs/INT3/qualify.py" "$T/runs/INT3/$1" "$2"
