#!/usr/bin/env bash
# Locked wrapper for l3_pairs.py (build/bench lock + GPU lock). Arguments are passed through.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
unset GPU_LOCK_ALLOW_BUSY
for v in ${!RELION_@}; do unset "$v"; done
exec timeout --kill-after=30s 6h flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" python3 -u "$(dirname "$(realpath "$0")")/l3_pairs.py" "$@"
