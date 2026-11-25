#!/usr/bin/env bash
# I53 focused test driver: interleaved repeats, 2 processes x 4 threads (L3 follower layout, no MPS).
# Usage: host_api_bench.sh OUTDIR [REPEATS] [PASSES]
set -euo pipefail
T=/opt/relion-opt-tools/testbed; B=$T/builds/host_api_bench
OUT=$1; REP=${2:-5}; PASSES=${3:-1500}
if [[ ${4:-} != --locked ]]; then unset GPU_LOCK_ALLOW_BUSY; exec env ARMS="${ARMS:-}" flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$OUT" "$REP" "$PASSES" --locked; fi
mkdir -p "$OUT"; sha256sum "$B" > "$OUT/bench.sha256"; git -C "$(dirname "$0")/.." rev-parse HEAD > "$OUT/source.sha"
nvidia-smi --query-gpu=name,clocks.sm,temperature.gpu --format=csv,noheader > "$OUT/gpu.txt"
for r in $(seq 1 "$REP"); do
  for arm in ${ARMS:-base pinned noevents nocopies kernels nosmall batched}; do
    "$B" "$arm" 4 "$PASSES" > "$OUT/r$r-$arm-p0.txt" & a=$!
    "$B" "$arm" 4 "$PASSES" > "$OUT/r$r-$arm-p1.txt" & b=$!
    wait $a $b
    echo "r$r $arm $(cat "$OUT/r$r-$arm-p0.txt") | $(cat "$OUT/r$r-$arm-p1.txt")"
  done
done | tee "$OUT/results.txt"
