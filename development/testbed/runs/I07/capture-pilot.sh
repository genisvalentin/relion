#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
H=$T/runs/I07
D=$(realpath -m "${1:?fresh result directory required}")
B=$T/builds/I07Capture
lock=/tmp/relion-opt-build-or-bench.lock
# Launch after the build job completes: build_wp.sh publishes receipts outside
# its build lock, so lock acquisition alone cannot guarantee complete hashes.
[[ ! -e $D && $(< "$B/source.sha") == 659582ab3941ed6de53f896689a76d9400adb753 ]]
receipt=$(cd "$B" && cat source.sha && sha256sum -c executables.sha256)
mkdir -p "$D"/{g3,bg}/capture
printf '%s\n' "$receipt" > "$D/build.txt"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export OPENBLAS_NUM_THREADS=1 RELION_BIN="$B/bin"
unset LAUNCH EXTRA_FLAGS SUBSET RANK_WRAPPER NRANKS GPU_LOCK_ALLOW_BUSY POOL PREREAD INI_HIGH LOCAL_ORDER RELION_EXE CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for v in ${!RELION_@}; do [[ $v == RELION_BIN ]] || unset "$v"; done
python3 "$H/replay-coarse.py" --selftest
for regime in g3 bg; do
  p=$D/$regime
  env=(RELION_I07_CAPTURE_DIR="$p/capture" OUTDIR="$p/run" NTHREADS=4)
  fixture=$T/fixtures/regimes/G3.sh
  opts=()
  if [[ $regime == bg ]]; then
    fixture=$T/fixtures/L3.sh
    env+=(NTHREADS=8 'EXTRA_FLAGS=--auto_iter_max 2')
    opts=(--both-halves)
  fi
  flock "$lock" "$T/gpu_lock.sh" env "${env[@]}" bash "$fixture" > "$p/run.log" 2>&1
  grep -qx 'EXIT_CODE 0' "$p/run.log"
  flock "$lock" python3 "$H/replay-coarse.py" "$p/capture" "${opts[@]}" > "$p/replay.txt"
  grep -qx 'I07_COARSE_REDUCER_PILOT_PASS' "$p/replay.txt"
  printf 'I07_CAPTURE_AND_REDUCER_PASS %s\n' "$regime"
  flock "$lock" bash "$T/tools/clean_run.sh" "$p"
done
