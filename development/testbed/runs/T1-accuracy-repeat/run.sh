#!/usr/bin/env bash
set -euo pipefail
cd /opt/relion-opt-tools/testbed
root=$PWD
r="$root/runs/T1-accuracy-repeat"
build=builds/T1-accuracy-reuse
src=src/wt/T1-accuracy-reuse
project=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
old="$root/runs/T1-accuracy-reuse"
export OPENBLAS_NUM_THREADS=1 PYTHONPATH="$root/runs/A1/pydeps"
unset GPU_LOCK_ALLOW_BUSY RELION_Q5_COARSE_WORKSPACE RELION_Q5_TRANSLATION_REUSE
sha256sum -c "$build/binary.sha256"
for label in reuse-r2 control-r2 control-r3 reuse-r3; do
    variant=${label%-r*}
    test ! -e "$r/$label.log"
    flock /tmp/relion-opt-build-or-bench.lock "$root/gpu_lock.sh" python3 "$src/tests/run_fixed_stage_profile.py" "$root" "$project" --build "$build" --output "$r/$label" --variant "$variant" > "$r/$label.log" 2>&1
    grep -E '^WALL_SECONDS|^EXIT_CODE' "$r/$label.log"
    grep -qx 'EXIT_CODE 0' "$r/$label.log"
    for half in 1 2; do test -s "$r/$label/run_half${half}_class001_unfil.mrc"; done
    python3 "$src/tests/report_fixed_stage_profile.py" "$r/$label/fixed" "$r/$label.log" > "$r/$label.stages.json"
    flock /tmp/relion-opt-build-or-bench.lock bash tools/postproc.sh "$r/$label" > "$r/$label.postproc.log" 2>&1
    sha256sum -c "$build/binary.sha256"
done
rc=0
for k in 2 3; do
    python3 tools/fsc_metrics.py --gate "$r/control-r$k" "$r/reuse-r$k" > "$r/paired-gate-r$k.txt" || rc=1
done
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 "$old/control" "$old/reuse" "$r/control-r2" "$r/reuse-r2" "$r/control-r3" "$r/reuse-r3" > "$r/gate-vs-pinned.txt" || rc=1
python3 "$r/summary.py"
exit "$rc"
