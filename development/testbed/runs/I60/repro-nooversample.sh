#!/usr/bin/env bash
# Isolate the inherited oversampling=0 CUDA failure, not part of I60's fix.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
B=$T/builds/V11-Ada
D=$(realpath -m "${1:?fresh results dir}")
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
ulimit -c 0
mkdir "$D"
(cd "$B"; sha256sum -c executables.sha256) > "$D/build-hashes.txt"
cp "$B/source.sha" "$D/source.sha"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
for v in ${!RELION_@}; do unset "$v"; done
unset GPU_LOCK_ALLOW_BUSY CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
cd "$P"
rc=0
"$T/gpu_lock.sh" "$B/bin/relion_refine" --i "$T/fixtures/sub200.star" --ref Refine3D/job019/run_class001.mrc \
  --K 1 --iter 1 --tau2_fudge 1 --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
  --healpix_order 1 --ini_high 12 --offset_range 1 --offset_step 2 --sym D2 --j 4 --pool 10 --random_seed 1 --pad 1 \
  --o "$D/run" --gpu 0 --oversampling 0 > "$D/run.log" 2>&1 || rc=$?
printf 'CUDA_NOOVERSAMPLE_BASELINE_EXIT %s\n' "$rc" | tee "$D/exit.txt"
exit "$rc"
