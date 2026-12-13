#!/usr/bin/env bash
# Build and replay the pinned direct K1 capture; no performance claims.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/I07
H=$T/runs/I07
B=$T/builds/I07CoarseScoring
D=$H/coarse-scoring-qual
K=/tmp/relion-opt-build-or-bench.lock
sha=${1:?pinned commit required}
[[ ! -e $B && ! -e $D ]]
mkdir -p "$B" "$D"
exec 9<>"$K"
flock 9
[[ $(git -C "$S" rev-parse HEAD) == "$sha" && -z $(git -C "$S" status --porcelain) ]]
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
unset LAUNCH EXTRA_FLAGS SUBSET RANK_WRAPPER NRANKS GPU_LOCK_ALLOW_BUSY POOL PREREAD INI_HIGH LOCAL_ORDER RELION_EXE CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for v in ${!RELION_@}; do unset "$v"; done
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA_ARCH=89 \
  -DCUDAToolkit_ROOT=/opt/cuda/current -DFETCH_WEIGHTS=OFF -DGUI=OFF > "$B/configure.log" 2>&1
cmake --build "$B" --parallel 12 --target refine refine_mpi > "$B/build.log" 2>&1
[[ $(git -C "$S" rev-parse HEAD) == "$sha" && -z $(git -C "$S" status --porcelain) ]]
printf '%s\n' "$sha" > "$B/source.sha"
(cd "$B" && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256 && sha256sum -c executables.sha256) | tee "$D/build.txt"
cd "$H"
python3 -m unittest discover -p 'test_replay*.py' > "$D/unit.log" 2>&1
status=0
for first in 112 640; do
  for fixture in G3 L5; do
    [[ $(</sys/class/power_supply/AC/online) == 1 ]]
    p=$D/$fixture/$first
    mkdir -p "$p/coarse"
    "$T/gpu_lock.sh" env RELION_BIN="$B/bin" OUTDIR="$p/run" NTHREADS=4 \
      RELION_A2_BATCH=0 RELION_D2C_IMPL=1 RELION_I07_FIRST_PARTICLE="$first" \
      RELION_I07_COARSE_SCORING=1 RELION_I07_CAPTURE_DIR="$p/coarse" \
      bash "$T/fixtures/regimes/$fixture.sh" > "$p/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$p/run.log"
    python3 replay-coarse.py "$p/coarse" > "$p/reducer.txt" 2> "$p/reducer.err"
    if python3 replay_coarse_scoring.py "$p/coarse" "$first" > "$p/scoring.txt" 2> "$p/scoring.err"; then
      echo "I07_K1_SCREEN_PASS $fixture $first"
    else
      echo "I07_K1_SCREEN_FAIL $fixture $first" >&2
      status=1
    fi
    bash "$T/tools/clean_run.sh" "$p" > "$p/cleanup.txt"
  done
  if (( status != 0 )); then break; fi
 done
exit "$status"
