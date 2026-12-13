#!/usr/bin/env bash
set -euo pipefail
root=/opt/relion-opt-tools/testbed
cd "$root"
d=$(dirname "$(realpath "$0")")
export RELION_BIN="$root/builds/S2-adaptive/bin" NTHREADS=4 NRANKS=3 PREREAD=--preread_images POOL=30 LOCAL_ORDER=4
export LD_LIBRARY_PATH="/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}" PYTHONPATH="$root/runs/A1/pydeps"
unset RANK_WRAPPER GPU_LOCK_ALLOW_BUSY
export CUDA_MPS_PIPE_DIRECTORY="$d/no-mps"
mkdir -p "$d/tmp"
export TMPDIR="$d/tmp"
grep -qx BUILD_EXIT=0 "$root/runs/S2-adaptive/build.log"
sha256sum "$RELION_BIN/relion_refine_mpi" > "$d/binary.sha256"
for cap in 0.5 1.0; do
  export OUTDIR="$d/angle-$cap" EXTRA_FLAGS="--maximum_angular_sampling $cap --auto_resol_angles --post_cc_maxsig"
  mkdir "$OUTDIR"
  printf 'CASE %s %s\n' "$OUTDIR" "$EXTRA_FLAGS"
  flock /tmp/relion-opt-build-or-bench.lock "$root/gpu_lock.sh" bash "$root/fixtures/L3.sh" > "$OUTDIR/refine.log" 2>&1
  grep -E '^WALL_SECONDS|^EXIT_CODE|Post-CC global iteration' "$OUTDIR/refine.log"
  grep -qx 'EXIT_CODE 0' "$OUTDIR/refine.log"
  grep -q 'Post-CC global iteration 2: coarse maxsig 100' "$OUTDIR/refine.log"
  bash "$root/tools/postproc.sh" "$OUTDIR"
  sha256sum --check "$d/binary.sha256"
done
python3 "$root/tools/fsc_metrics.py" --gate "$root/runs/S2-adaptive/off" "$d/angle-0.5" "$d/angle-1.0" | tee "$d/gate.log"
