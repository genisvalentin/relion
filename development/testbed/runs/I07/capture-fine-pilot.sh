#!/usr/bin/env bash
# Diagnostic only: same-call coarse and fine capture on the built I07 worktree.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
H=$T/runs/I07
D=$(realpath -m "${1:?fresh result directory required}")
B=$T/builds/I07FineCapture
lock=/tmp/relion-opt-build-or-bench.lock
[[ ! -e $D && $(< "$B/source.sha") == b57d3efe48cf166a0b7804432e416cc894b07ba6 ]]
receipt=$(cd "$B" && cat source.sha && sha256sum -c executables.sha256)
mkdir -p "$D"
printf '%s\n' "$receipt" > "$D/build.txt"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export OPENBLAS_NUM_THREADS=1
unset LAUNCH EXTRA_FLAGS SUBSET RANK_WRAPPER NRANKS GPU_LOCK_ALLOW_BUSY POOL PREREAD INI_HIGH LOCAL_ORDER RELION_EXE CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for v in ${!RELION_@}; do unset "$v"; done
for mode in global local; do
  p=$D/$mode
  mkdir -p "$p"/{coarse,fine}
  fixture=G3
  [[ $mode != local ]] || fixture=L5
  flock "$lock" "$T/gpu_lock.sh" env RELION_BIN="$B/bin" NTHREADS=4 OUTDIR="$p/run" \
    RELION_I07_CAPTURE_DIR="$p/coarse" RELION_I07_FINE_CAPTURE_DIR="$p/fine" \
    bash "$T/fixtures/regimes/$fixture.sh" > "$p/run.log" 2>&1
  grep -qx 'EXIT_CODE 0' "$p/run.log"
  flock "$lock" python3 "$H/replay_fine.py" "$p/fine" "$p/coarse" --mode "$mode" > "$p/replay.txt"
  grep -qx 'I07_FINE_REDUCER_PILOT_PASS' "$p/replay.txt"
  printf 'I07_FINE_CAPTURE_PASS %s\n' "$mode"
done
