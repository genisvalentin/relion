#!/usr/bin/env bash
set -euo pipefail
set -o noclobber
cd /opt/relion-opt-tools/testbed
src=src/wt/T1-accuracy-reuse
build=builds/T1-accuracy-reuse
run=runs/T1-accuracy-reuse
project=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
export OPENBLAS_NUM_THREADS=1
exec 8>>/tmp/relion-opt-build-or-bench.lock
flock -x 8
grep -qx 'BUILD_EXIT=0' "$build/build-native.log"
/opt/cuda/current/bin/cuobjdump --list-elf "$build/bin/relion_refine_mpi" > "$build/cubins.txt"
grep -q sm_89 "$build/cubins.txt"
sha256sum "$build/bin/relion_refine_mpi" > "$build/binary.sha256"
launch() {
  local variant=$1 output=$2
  sha256sum -c "$build/binary.sha256"
  ./gpu_lock.sh python3 "$src/tests/run_fixed_stage_profile.py" "$PWD" "$project" \
    --build "$build" --output "$run/$output" --variant "$variant" > "$run/$output.log" 2>&1
  grep -qx 'EXIT_CODE 0' "$run/$output.log"
}
launch audit-no-ctf audit-no-ctf
launch audit-ctf audit-ctf
python3 "$src/tests/check_accuracy_reuse.py" "$run/audit-no-ctf.log" "$run/audit-ctf.log" > "$run/audit.txt"
for item in control reuse; do
  launch "$item" "$item"
  for f in run_class001.mrc run_half1_class001_unfil.mrc run_half2_class001_unfil.mrc run_data.star; do
    test -s "$run/$item/$f"
  done
  python3 "$src/tests/report_fixed_stage_profile.py" "$run/$item/fixed" "$run/$item.log" > "$run/$item.stages.json"
  tools/postproc.sh "$run/$item" > "$run/$item.postproc.log" 2>&1
done
python3 tools/fsc_metrics.py --gate "$run/control" "$run/reuse" > "$run/fsc-vs-control.txt"
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 "$run/control" "$run/reuse" > "$run/fsc-vs-baseline-pad1.txt"
