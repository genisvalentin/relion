#!/usr/bin/env bash
# I61: oversampling-0 CUDA abort (glibc heap corruption in the first E-step), bisection on the I60 reproducer
# (beta-gal sub200, order 1, D2, --oversampling 0, --offset_range 1 --offset_step 2 -> one translation).
# Arms: stock RELION (relion-fixed), INT19 default, INT19 with single optimisations off, INT19 under glibc checks.
# usage: bisect.sh OUTDIR   (takes the bench lock; ~1 min per arm)
set -uo pipefail
T=/opt/relion-opt-tools/testbed
D=$(realpath -m "${1:?fresh results dir}")
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
ulimit -c 0
mkdir "$D"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
for v in ${!RELION_@}; do unset "$v"; done
unset GPU_LOCK_ALLOW_BUSY CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
cd "$P"
arm() {   # arm NAME BINARY [ENV=VAL ...]
  local name=$1 bin=$2; shift 2
  mkdir "$D/$name"
  printf '%s\n' "$bin" "$@" > "$D/$name/arm.txt"
  local rc=0
  env "$@" "$T/gpu_lock.sh" "$bin" --i "$T/fixtures/sub200.star" --ref Refine3D/job019/run_class001.mrc \
    --K 1 --iter 1 --tau2_fudge 1 --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
    --healpix_order 1 --ini_high 12 --offset_range 1 --offset_step 2 --sym D2 --j 4 --pool 10 --random_seed 1 --pad 1 \
    --o "$D/$name/run" --gpu 0 --oversampling 0 > "$D/$name/run.log" 2>&1 || rc=$?
  printf 'I61_ARM %s exit %s %s\n' "$name" "$rc" "$(grep -m1 -E 'glibc|malloc|corrupt|ERROR|Segmentation' "$D/$name/run.log" | cut -c1-140)"
  rm -f "$D/$name"/run_*.mrc "$D/$name"/run_*.mrcs
}
arm stock /opt/relion-opt-tools/relion-fixed/bin/relion_refine
arm int19 "$T/builds/INT19/bin/relion_refine"
arm int19-a2off "$T/builds/INT19/bin/relion_refine" RELION_A2_BATCH=0
arm int19-s10off "$T/builds/INT19/bin/relion_refine" RELION_H7_S10=0
arm int19-fd3off "$T/builds/INT19/bin/relion_refine" RELION_H13_FD3=0 RELION_FD1=0
arm int19-mcheck "$T/builds/INT19/bin/relion_refine" MALLOC_CHECK_=3 MALLOC_PERTURB_=165
du -sh "$D"
echo I61_BISECT_DONE
