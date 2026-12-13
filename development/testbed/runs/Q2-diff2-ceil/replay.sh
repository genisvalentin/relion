#!/usr/bin/env bash
set -euo pipefail
cd /opt/relion-opt-tools/testbed
root=$PWD/runs/Q2-diff2-ceil
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir "$root/replay"
exec 8>/tmp/relion-opt-build-or-bench.lock; flock 8
for label in G3 L5; do
  case "$label" in G3) source=$PWD/runs/L1/capture0/capture_0;; L5) source=$PWD/runs/L1/capture_L5/capture_0;; esac
  for v in INT2 Q2-diff2-ceil; do
    ./gpu_lock.sh "$root/replay_diff2_readonly_$v" "$source" "$root/replay/${label}_${v}.f32" > "$root/replay/${label}_${v}.log" 2>&1
  done
done
for i in 1 2 3; do
  if [[ "$i" == 2 ]]; then order=(Q2-diff2-ceil INT2); else order=(INT2 Q2-diff2-ceil); fi
  for v in "${order[@]}"; do
    dir="$root/replay/exact_${v}_rep$i"; mkdir "$dir"
    ./gpu_lock.sh "$root/exact_diff2_$v" "$dir" > "$dir/timing.log" 2> "$dir/host.log"
  done
done
mkdir "$root/replay/zero_racecheck"
./gpu_lock.sh /opt/cuda/current/bin/compute-sanitizer --tool racecheck --error-exitcode 99 --kernel-name 'kns=cuda_kernel_diff2_fine' --launch-count 1 "$root/exact_diff2_Q2-diff2-ceil" "$root/replay/zero_racecheck" > "$root/replay/zero_racecheck/sanitizer.log" 2>&1
