#!/usr/bin/env bash
set -euo pipefail
root=/opt/relion-opt-tools/testbed
cd "$root"
d=$(dirname "$(realpath "$0")")
export RELION_BIN="$root/builds/S2-adaptive/bin" NTHREADS=4 NRANKS=3 PREREAD=--preread_images POOL=30 LOCAL_ORDER=4
export LD_LIBRARY_PATH="/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}" PYTHONPATH="$root/runs/A1/pydeps"
unset RANK_WRAPPER GPU_LOCK_ALLOW_BUSY RELION_Q5_COARSE_WORKSPACE RELION_T1_ACCURACY_REUSE RELION_Q5_TRANSLATION_REUSE
export CUDA_MPS_PIPE_DIRECTORY="$d/no-mps"
mkdir -p "$d/tmp"
export TMPDIR="$d/tmp"
grep -qx BUILD_EXIT=0 "$root/runs/S2-adaptive/build.log"
cp "$root/runs/S1S2-sweep.StT4qP/binary.sha256" "$d/binary.sha256"
sha256sum --check "$d/binary.sha256"
exec 8>/tmp/relion-opt-build-or-bench.lock
flock -x 8
outdirs=()
for case in 1.0-r2 0.5-r2 0.5-r3 1.0-r3; do
  cap=${case%-*}
  export OUTDIR="$d/angle-$case" EXTRA_FLAGS="--maximum_angular_sampling $cap --auto_resol_angles --post_cc_maxsig"
  mkdir "$OUTDIR"
  outdirs+=("$OUTDIR")
  nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv > "$OUTDIR/gpu-start.csv"
  "$root/gpu_lock.sh" bash "$root/fixtures/L3.sh" > "$OUTDIR/refine.log" 2>&1
  grep -E '^WALL_SECONDS|^EXIT_CODE' "$OUTDIR/refine.log"
  grep -qx 'EXIT_CODE 0' "$OUTDIR/refine.log"
  grep -q 'Post-CC global iteration 2: coarse maxsig 100' "$OUTDIR/refine.log"
  for half in 1 2; do test -s "$OUTDIR/run_half${half}_class001_unfil.mrc"; done
  nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv > "$OUTDIR/gpu-end.csv"
  bash "$root/tools/postproc.sh" "$OUTDIR"
  sha256sum --check "$d/binary.sha256"
done
rc=0
python3 "$root/tools/fsc_metrics.py" --gate "$root/runs/S2-adaptive/off" "${outdirs[@]}" > "$d/gate-vs-off.log" || rc=1
python3 "$root/tools/fsc_metrics.py" --gate "$root/runs/L3/baseline_pad1" "${outdirs[@]}" > "$d/gate-vs-pad1.log" || rc=1
exit "$rc"
