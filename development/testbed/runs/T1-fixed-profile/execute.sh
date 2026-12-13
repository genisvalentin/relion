#!/usr/bin/env bash
set -euo pipefail
cd /opt/relion-opt-tools/testbed
src=src/wt/T1-fixed-profile
build=builds/T1-fixed-profile
run=runs/T1-fixed-profile
project=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
exec 8>/tmp/relion-opt-build-or-bench.lock
flock -x 8
rc=0
set +e
(
  set -e
  cmake --fresh -S "$src" -B "$build" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA_ARCH=89 \
     -DGUI=OFF -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc -DCUDAToolkit_ROOT=/opt/cuda/current
  cmake --build "$build" --target refine_mpi -j 8
) > "$build/build-native.log" 2>&1
rc=$?
set -e
printf 'BUILD_EXIT=%s\n' "$rc" >> "$build/build-native.log"
test "$rc" = 0
/opt/cuda/current/bin/cuobjdump --list-elf "$build/bin/relion_refine_mpi" > "$build/cubins.txt"
grep -q sm_89 "$build/cubins.txt"
./gpu_lock.sh python3 "$src/tests/run_fixed_stage_profile.py" "$PWD" "$project" > "$run/L3.log" 2>&1
python3 "$src/tests/report_fixed_stage_profile.py" "$run/L3/fixed" "$run/L3.log" > "$run/stages.json"
for f in run_class001.mrc run_half1_class001_unfil.mrc run_half2_class001_unfil.mrc run_data.star; do
  test -s "$run/L3/$f"
done
tools/postproc.sh "$run/L3" > "$run/postproc.log" 2>&1
python3 tools/fsc_metrics.py --gate runs/L3x/C1_code_only "$run/L3" > "$run/fsc-vs-C1.txt"
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 "$run/L3" > "$run/fsc-vs-baseline-pad1.txt"
