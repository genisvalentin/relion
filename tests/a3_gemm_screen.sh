#!/usr/bin/env bash
# A3 GEMM screen: build tests/a3_gemm_screen.cu (sm_89, cuBLAS) and run it on RG3 (ribosome) and G3 (beta-gal)
# captures. Takes the shared build/bench lock + GPU lock. Artifacts: $OUT/{build.log,source.sha,*.json,*.log,summary.md}
# Usage: tests/a3_gemm_screen.sh [repeats=7]
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")
OUT=${A3_GEMM_OUT:-$T/runs/A3/gemm-screen}
REP=${1:-7}
if [[ ${2:-} != --locked ]]; then
    unset GPU_LOCK_ALLOW_BUSY
    exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$REP" --locked
fi
[[ -z $(git -C "$S" status --porcelain -- src tests) ]] || { echo "dirty source tree" >&2; exit 2; }
mkdir -p "$OUT"
git -C "$S" rev-parse HEAD > "$OUT/source.sha"
NVCC=/opt/cuda/current/bin/nvcc
BIN=$OUT/a3_gemm_screen
CMD="$NVCC -std=c++17 -O2 --generate-code=arch=compute_89,code=[compute_89,sm_89] --default-stream per-thread \
-Xcompiler -fopenmp -DACC_CPU=1 -DACC_CUDA=2 -DACC_HIP=3 -DHAVE_SINCOS -D_CUDA_ENABLED \
-I$S -I$T/builds/A3 $S/tests/a3_gemm_screen.cu -lcublas -o $BIN"
echo "$CMD" > "$OUT/build.cmd"
$CMD > "$OUT/build.log" 2>&1
sha256sum "$BIN" > "$OUT/executable.sha256"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
unset NVIDIA_TF32_OVERRIDE
for v in ${!RELION_@}; do unset "$v"; done
{ uptime; nvidia-smi --query-gpu=name,clocks.sm,clocks.max.sm,temperature.gpu,power.draw --format=csv; } > "$OUT/host.txt"
RG3=$T/runs/A3/rib/capture-RG3/capture
G3=$T/runs/I23/qualify-1/G3-on/capture
for X in RG3 G3; do
    D=$RG3; [[ $X == G3 ]] && D=$G3
    nvidia-smi --query-gpu=timestamp,clocks.sm,power.draw,temperature.gpu,clocks_event_reasons.active --format=csv -lms 100 > "$OUT/$X.clocks.csv" &
    CL=$!
    "$BIN" "$OUT/$X.json" "$REP" "$D"/rank0-call{0..7}.bin | tee "$OUT/$X.log"
    kill $CL; wait $CL 2>/dev/null || true
    sleep 20   # let the laptop GPU cool between captures
done
nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv >> "$OUT/host.txt"
python3 "$S/tests/a3_gemm_summary.py" "$OUT" > "$OUT/summary.md"
cat "$OUT/summary.md"
