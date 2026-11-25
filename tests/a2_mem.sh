#!/usr/bin/env bash
# Peak device memory (nvidia-smi memory.used, 100 ms samples) of one G3 run per arm. Usage: a2_mem.sh OUTDIR ARM...
set -euo pipefail
T=/opt/relion-opt-tools/testbed
if [[ ${A2_LOCKED:-} != 1 ]]; then unset GPU_LOCK_ALLOW_BUSY; export A2_LOCKED=1; exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$@"; fi
C=$(realpath -m "$1"); shift; mkdir -p "$C"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1
for a in "$@"; do
  label=${a%%@*}; rest=${a#*@}; build=${rest%%:*}; envs=""; [[ $rest == *:* ]] && envs=${rest#*:}
  for v in ${!RELION_@}; do unset "$v"; done
  IFS=',' read -ra kv <<< "$envs"; for e in "${kv[@]}"; do [[ -n $e ]] && export "$e"; done
  d=$C/$label; mkdir -p "$d/tmp"
  nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits -lms 100 > "$d/mem.txt" & sp=$!
  RELION_BIN=$T/$build/bin TMPDIR=$d/tmp OUTDIR=$d/run bash $T/fixtures/regimes/G3.sh > "$d/regime.log" 2>&1 || true
  kill $sp; wait $sp 2>/dev/null || true
  echo "$label peak_MiB=$(sort -n "$d/mem.txt" | tail -1) $(grep WALL_SECONDS $d/regime.log)" | tee -a "$C/mem_summary.txt"
  find "$d" -name '*.mrc*' -delete; rm -rf "$d/tmp"
done
