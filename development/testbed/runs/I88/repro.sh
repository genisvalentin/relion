#!/usr/bin/env bash
# I88 real-workload reproduction: one global-search iteration (G3 regime: HEALPix order 3, reference at 12 A) on
# sub200 with a wide translational search (--offset_range 14 --offset_step 1 -> ~613 coarse / ~2450 fine translations,
# within ACC_TILED_MAX_TRANSLATIONS = 4000, so BP8 is dispatched). V11-Ada (5897ed9d): BP8 (default) vs BB7
# (RELION_BP8=0, the dispatch-guard path). BP8_DUMP is not used. Takes the bench lock and gpu_lock.sh per arm.
# usage: repro.sh BUILD OUTDIR   (e.g. repro.sh V11-Ada runs/I88/repro-r1)
set -u
T=/opt/relion-opt-tools/testbed
B=$T/builds/${1:?build}; D=$T/${2:?outdir}
PROJ=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
FIX=$T/fixtures
REF=$PROJ/Refine3D/job019/run_class001.mrc
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p "$D"
( cd "$B" && sha256sum -c --quiet executables.sha256 ) || exit 2
for arm in bp8 bb7; do
  O=$D/$arm; rm -rf "$O"; mkdir -p "$O"
  envs=(); [[ $arm == bb7 ]] && envs=(RELION_BP8=0)
  echo "== $arm $(date +%H:%M:%S)"
  ( cd "$PROJ" && flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env ${envs[@]+"${envs[@]}"} "$B/bin/relion_refine" \
      --i $FIX/sub200.star --ref $REF --o $O/run --K 1 --iter 1 --tau2_fudge 1 \
      --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
      --oversampling 1 --offset_range 14 --offset_step 1 --sym C1 --healpix_order 3 --ini_high 12 \
      --gpu 0 --j 4 --pool 10 --preread_images --dont_combine_weights_via_disc --random_seed 1 --pad 1 ) > "$O/run.log" 2>&1
  rc=$?
  echo "rc_$arm=$rc"
  grep -aE "illegal memory|ERROR|error|Offset search range|translations" "$O/run.log" | head -8
  ls "$O" | head -20 | tr '\n' ' '; echo
done
# keep logs and STAR summaries only (disk rule)
find "$D" -type f \( -name '*.mrc' -o -name '*.mrcs' \) -delete
echo I88_REPRO_DONE
