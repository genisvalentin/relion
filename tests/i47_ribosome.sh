#!/usr/bin/env bash
# Usage: i47_ribosome.sh {engage|screen|pairs} /opt/relion-opt-tools/testbed/runs/I47/<campaign> [N]
set -euo pipefail
T=/opt/relion-opt-tools/testbed
unset GPU_LOCK_ALLOW_BUSY
for v in ${!RELION_@}; do unset "$v"; done
timeout --kill-after=30s 10h flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" \
    python3 -u "$(dirname "$(realpath "$0")")/i47_ribosome.py" "$@"
