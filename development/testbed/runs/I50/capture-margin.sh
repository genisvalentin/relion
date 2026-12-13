#!/usr/bin/env bash
# Diagnostic only: join the production TF32, rescored and full-direct scores.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/I50
H=$T/runs/I50
B=$T/builds/I50MarginCapture
D=$H/same-call-qual
K=/tmp/relion-opt-build-or-bench.lock
sha=${1:?pinned commit required}
mode=${2:-build}
if [[ $mode == --holdout ]]; then
  D=$H/same-call-holdout
  windows=(224 864)
else
  [[ $mode == build && ! -e $B ]]
  windows=(112 640)
fi
[[ ! -e $D ]]
exec 9<>"$K"
flock 9
[[ $(git -C "$S" rev-parse HEAD) == "$sha" && -z $(git -C "$S" status --porcelain) ]]
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
mkdir "$D"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
unset LAUNCH EXTRA_FLAGS SUBSET RANK_WRAPPER NRANKS GPU_LOCK_ALLOW_BUSY POOL PREREAD INI_HIGH LOCAL_ORDER RELION_EXE CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for v in ${!RELION_@}; do unset "$v"; done
if [[ $mode == build ]]; then
  mkdir "$B"
  cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA_ARCH=89 \
    -DCUDAToolkit_ROOT=/opt/cuda/current -DFETCH_WEIGHTS=OFF -DGUI=OFF > "$B/configure.log" 2>&1
  cmake --build "$B" --parallel 12 --target refine refine_mpi > "$B/build.log" 2>&1
  [[ $(git -C "$S" rev-parse HEAD) == "$sha" && -z $(git -C "$S" status --porcelain) ]]
  printf '%s\n' "$sha" > "$B/source.sha"
  (cd "$B" && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256)
fi
[[ $(<"$B/source.sha") == "$sha" ]]
(cd "$B" && sha256sum -c executables.sha256) | tee "$D/build.txt"
for first in "${windows[@]}"; do
  for fixture in G3 RE2; do
    [[ $(</sys/class/power_supply/AC/online) == 1 ]]
    p=$D/$fixture/$first
    mkdir -p "$p/coarse"
    "$T/gpu_lock.sh" env RELION_BIN="$B/bin" OUTDIR="$p/run" NTHREADS=4 \
      RELION_A0_FALLBACK_BATCHES=0 RELION_I07_FIRST_PARTICLE="$first" \
      RELION_I50_CAPTURE=1 RELION_I07_CAPTURE_DIR="$p/coarse" \
      bash "$T/fixtures/regimes/$fixture.sh" > "$p/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$p/run.log"
    compgen -G "$p/coarse/*.i50-exact.f32" >/dev/null
    echo "I50_MARGIN_CAPTURED $fixture $first"
    bash "$T/tools/clean_run.sh" "$p" > "$p/cleanup.txt"
  done
done
