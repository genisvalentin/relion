#!/usr/bin/env bash
# Locked FIX-BG-L3 run under the CUDA copy census shim (diagnostic, not timed).
# Usage: census_l3.sh OUTDIR [BUILD=builds/I52]
set -euo pipefail
T=/opt/relion-opt-tools/testbed; OUT=$1; B=${2:-builds/I52}
if [[ ${3:-} != --locked ]]; then unset GPU_LOCK_ALLOW_BUSY; exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$OUT" "$B" --locked; fi
[[ -e $OUT ]] && { echo exists; exit 2; }
mkdir -p "$OUT/census" "$OUT/tmp"
for v in ${!RELION_@}; do unset "$v"; done
export RELION_BIN=$T/$B/bin OUTDIR=$OUT/run TMPDIR=$OUT/tmp OPENBLAS_NUM_THREADS=1
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export RANK_WRAPPER="env CENSUS_DIR=$OUT/census LD_PRELOAD=$T/builds/libcuda_census.so"
bash $T/fixtures/L3.sh > "$OUT/L3.log" 2>&1
grep -q "EXIT_CODE 0" "$OUT/L3.log"
find "$OUT/run" -name '*.mrc' -delete
echo DONE
