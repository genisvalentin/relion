#!/usr/bin/env bash
set -euo pipefail
TB="$(cd "$(dirname "$0")/.." && pwd)"
REGIME="${1:-G3}"
TAG="${2:-$(date -u +%Y%m%dT%H%M%SZ)}"
case "$REGIME" in G3|L5) ;; *) echo "usage: $0 G3|L5 [tag]" >&2; exit 2;; esac
export TMPDIR="$TB/tmp"
export LD_LIBRARY_PATH="/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}"
export RELION_BIN="${RELION_BIN:-$TB/builds/L1-bench/bin}"
export NTHREADS="${NTHREADS:-4}"
export RELION_L1_CAPTURE_DIR="$TB/runs/L1/$TAG/capture"
export OUTDIR="$TB/runs/L1/$TAG/$REGIME"
if [[ -e "$RELION_L1_CAPTURE_DIR/capture_0" ]]; then
  echo "refusing to overwrite existing capture: $RELION_L1_CAPTURE_DIR/capture_0" >&2; exit 3
fi
mkdir -p "$RELION_L1_CAPTURE_DIR" "$TB/runs/L1/$TAG/logs"
cd "$TB"
./gpu_lock.sh bash "fixtures/regimes/$REGIME.sh" >"runs/L1/$TAG/logs/$REGIME.log" 2>&1
cat "runs/L1/$TAG/logs/$REGIME.log" | grep -E 'WALL_SECONDS|EXIT_CODE' || true
test -s "$RELION_L1_CAPTURE_DIR/capture_0/manifest.json"
printf 'CAPTURE_DIR=%s\n' "$RELION_L1_CAPTURE_DIR/capture_0"
