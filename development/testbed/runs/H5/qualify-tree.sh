#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=$(realpath -m "${1:?fresh output}")
B=$T/builds/H5Tree
TREE=${2:?source tree}
mode=${3:-all}
PROJ=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
exec 9<>/tmp/relion-opt-build-or-bench.lock
flock 9
[[ $(<"$B/source.tree") == "$TREE" ]]
syms=(C1 D2)
ini_high=4.5
join=40
if [[ $mode == --noise-controls ]]; then
  (cd "$B" && sha256sum -c executables.sha256) > "$D/noise-build.txt"
  arms=(repeat2 repeat3 repeat4)
else
  [[ $mode == all || $mode == --c1-lower-start ]]
  mkdir "$D"
  (cd "$B" && sha256sum -c executables.sha256) > "$D/build.txt"
  arms=(off repeat on check)
  if [[ $mode == --c1-lower-start ]]; then
    syms=(C1)
    arms=(off on check)
    ini_high=10
    join=0
  fi
fi
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
power() {
  [[ $(</sys/class/power_supply/AC/online) == 1 ]]
  [[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
}
cd "$PROJ"
for sym in "${syms[@]}"; do
  for arm in "${arms[@]}"; do
    power
    p="$D/$sym/$arm"
    mkdir -p "$(dirname "$p")"
    mkdir "$p"
    envs=()
    if [[ $arm == off || $arm == repeat* ]]; then envs=(RELION_H5_TREE=0); fi
    if [[ $arm == check ]]; then envs=(RELION_BB1_CHECK=1); fi
    "$T/gpu_lock.sh" env "${envs[@]}" mpirun --allow-run-as-root -n 3 "$B/bin/relion_refine_mpi" \
      --i "$T/fixtures/sub1000.star" --ref Refine3D/job019/run_class001.mrc --o "$p/run" \
      --auto_refine --split_random_halves --auto_iter_max 2 --healpix_order 8 --auto_local_healpix_order 8 \
      --sigma_ang 0.3 --ini_high "$ini_high" --low_resol_join_halves "$join" --sym "$sym" \
      --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent --oversampling 1 \
      --offset_range 2 --offset_step 2 --gpu 0 --j 4 --pool 10 --preread_images --dont_combine_weights_via_disc \
      --random_seed 1 --pad 1 > "$p/run.log" 2>&1
    for i in 001 002; do
      grep -Eq '^_rlnHealpixOrder +8 *$' "$p/run_it${i}_sampling.star"
      test -s "$p/run_it${i}_data.star"
      test -s "$p/run_it${i}_half1_class001.mrc"
      test -s "$p/run_it${i}_half2_class001.mrc"
    done
    if [[ $arm == check ]]; then
      grep -q 'H5_TREE_CHECK coarse_order=8' "$p/run.log"
      ! grep -q 'BB1_CHECK: culled direction selection differs' "$p/run.log"
    fi
    echo "H5_HIGH_ORDER_RUN_PASS $sym $arm"
  done
done
if [[ $mode != all ]]; then exit 0; fi
for n in 1 2; do
  power
  p="$D/L3/cand$n"
  mkdir -p "$p"
  "$T/gpu_lock.sh" env RELION_BIN="$B/bin" NTHREADS=8 OUTDIR="$p/run" bash "$T/fixtures/L3.sh" > "$p/run.log" 2>&1
  grep -qx 'EXIT_CODE 0' "$p/run.log"
  bash "$T/tools/postproc.sh" "$p/run"
  python3 "$T/tools/fsc_metrics.py" --gate "$T/runs/L3/baseline_pad1" "$p/run" | tee "$p/gate.txt"
  grep -q 'strict=PASS' "$p/gate.txt"
done
