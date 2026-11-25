#!/usr/bin/env bash
# B3 M3 rank screen, GPU part: build tests/b3_dump.cu and dump production coarse operands of the RG3 / G3
# captures (calls 0..7) for host float64 analysis (tests/b3_rank_screen.py). Takes build/bench lock + GPU lock.
# Usage: tests/b3_dump.sh
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")
OUT=${B3_OUT:-$T/runs/B3/m3-screen}
if [[ ${1:-} != --locked ]]; then
    unset GPU_LOCK_ALLOW_BUSY
    exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" --locked
fi
[[ -z $(git -C "$S" status --porcelain -- src tests) ]] || { echo "dirty source tree" >&2; exit 2; }
mkdir -p "$OUT"
git -C "$S" rev-parse HEAD > "$OUT/source.sha"
NVCC=/opt/cuda/current/bin/nvcc
BIN=$OUT/b3_dump
CMD="$NVCC -std=c++17 -O2 --generate-code=arch=compute_89,code=[compute_89,sm_89] --default-stream per-thread \
-Xcompiler -fopenmp -DACC_CPU=1 -DACC_CUDA=2 -DACC_HIP=3 -DHAVE_SINCOS -D_CUDA_ENABLED \
-I$S -I$T/builds/A3 $S/tests/b3_dump.cu -lcublas -o $BIN"
echo "$CMD" > "$OUT/build.cmd"
$CMD > "$OUT/build.log" 2>&1
sha256sum "$BIN" > "$OUT/executable.sha256"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
unset NVIDIA_TF32_OVERRIDE
for v in ${!RELION_@}; do unset "$v"; done
RG3=$T/runs/A3/rib/capture-RG3/capture
G3=$T/runs/I23/qualify-1/G3-on/capture
for X in RG3 G3; do
    D=$RG3; [[ $X == G3 ]] && D=$G3
    mkdir -p "$OUT/dump-$X"
    "$BIN" "$OUT/dump-$X" "$D"/rank0-call{0..7}.bin | tee "$OUT/dump-$X.log"
done
