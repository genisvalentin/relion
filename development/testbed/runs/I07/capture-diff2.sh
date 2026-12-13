#!/usr/bin/env bash
# Fine-score replay on a fixed set of eight consecutive particle IDs.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
H=$T/runs/I07
D=$(realpath -m "${1:?fresh result directory required}")
B=$T/builds/I07FineCapture
lock=/tmp/relion-opt-build-or-bench.lock
first=${2:-250}
interpolation=${3:-separable}
[[ $first =~ ^[0-9]+$ && ( $interpolation == ada || $interpolation == separable ) ]]
[[ ! -e $D && $(< "$B/source.sha") == d654812dfb9a9f43f7960ba05618d850878d5e78 ]]
receipt=$(cd "$B" && cat source.sha && sha256sum -c executables.sha256)
mkdir -p "$D"
printf '%s\n' "$receipt" > "$D/build.txt"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export OPENBLAS_NUM_THREADS=1
unset LAUNCH EXTRA_FLAGS SUBSET RANK_WRAPPER NRANKS GPU_LOCK_ALLOW_BUSY POOL PREREAD INI_HIGH LOCAL_ORDER RELION_EXE CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for v in ${!RELION_@}; do unset "$v"; done
status=0
for fixture in G3 L5; do
  p=$D/$fixture
  mkdir -p "$p"/{coarse,fine}
  flock "$lock" "$T/gpu_lock.sh" env RELION_BIN="$B/bin" NTHREADS=4 OUTDIR="$p/run" \
    RELION_I07_CAPTURE_DIR="$p/coarse" RELION_I07_FINE_CAPTURE_DIR="$p/fine" \
    RELION_I07_FINE_SCORING=1 RELION_I07_FIRST_PARTICLE="$first" \
    bash "$T/fixtures/regimes/$fixture.sh" > "$p/run.log" 2>&1
  grep -qx 'EXIT_CODE 0' "$p/run.log"
  mode=global; [[ $fixture != L5 ]] || mode=local
  flock "$lock" python3 "$H/replay_fine.py" "$p/fine" "$p/coarse" --mode "$mode" > "$p/reducer.txt"
  if flock "$lock" python3 "$H/replay_diff2.py" "$p/fine" "$p/coarse" --first "$first" --interpolation "$interpolation" > "$p/scoring.txt" 2> "$p/scoring.err"; then
    printf 'I07_DIFF2_CASE_PASS %s\n' "$fixture"
  else
    printf 'I07_DIFF2_CASE_FAILED %s\n' "$fixture" >&2
    status=1
  fi
done
exit "$status"
