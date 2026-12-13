#!/usr/bin/env bash
# Fixed disjoint particle windows. Reducer only: no packed-projector dumps.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
T=/opt/relion-opt-tools/testbed
B=$T/builds/I07FineCapture
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m "${1:?fresh result directory required}")
shift
fixtures=("$@")
if [[ ${#fixtures[@]} == 0 ]]; then fixtures=(G3 L5); fi
for fixture in "${fixtures[@]}"; do
  [[ $fixture == G3 || $fixture == L4 || $fixture == L5 ]]
done
[[ ! -e $D && $(< "$B/source.sha") == d654812dfb9a9f43f7960ba05618d850878d5e78 ]]
receipt=$(cd "$B" && cat source.sha && sha256sum -c executables.sha256)
mkdir -p "$D"
printf '%s\n' "$receipt" > "$D/build.txt"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export OPENBLAS_NUM_THREADS=1
unset LAUNCH EXTRA_FLAGS SUBSET RANK_WRAPPER NRANKS GPU_LOCK_ALLOW_BUSY POOL PREREAD INI_HIGH LOCAL_ORDER RELION_EXE CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for v in ${!RELION_@}; do unset "$v"; done
for first in 80 160 320 400 480 560 800 920; do
  for fixture in "${fixtures[@]}"; do
    p=$D/$fixture/$first
    mkdir -p "$p/fine"
    flock "$L" "$T/gpu_lock.sh" env RELION_BIN="$B/bin" NTHREADS=4 OUTDIR="$p/run" \
      RELION_I07_FINE_CAPTURE_DIR="$p/fine" RELION_I07_FIRST_PARTICLE="$first" \
      bash "$T/fixtures/regimes/$fixture.sh" > "$p/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$p/run.log"
    printf 'I07_CUTOFF_SCREEN_CAPTURE %s %d\n' "$fixture" "$first"
  done
done
flock "$L" python3 summarize-cutoff.py "$D" "${fixtures[@]}" | tee "$D/cutoff.json"
