#!/usr/bin/env bash
# Q5b slice 1 gate 2: same-binary parity, RELION_SIGFINAL=0 (original readbacks) vs default (fused finalisation),
# on the FIX-BG-L2 regimes, scored against fixtures/thresholds_pad1.json exact_thresholds (FP-reordering floor).
# Usage: [OFF_ENV=RELION_SIGFINAL=0] [WT=Q5b] q5b_parity.sh OUTDIR [BUILD=builds/Q5b] [REGIMES="L5 G3 L4 G2"]
# OFF_BUILD=builds/X runs the "off" arm on another build (cross-binary parity, e.g. build-system changes).
# OFF_ENV is the env assignment that selects the original path for the "off" arm; WT the worktree name under src/wt.
set -euo pipefail
T=/opt/relion-opt-tools/testbed; C=$1; B=${2:-builds/Q5b}; REG=${3:-L5 G3 L4 G2}
OFF_ENV=${OFF_ENV:-RELION_SIGFINAL=0}; WT=${WT:-Q5b}; OFF_BUILD=${OFF_BUILD:-}; export OFF_ENV WT OFF_BUILD
if [[ ${4:-} != --locked ]]; then unset GPU_LOCK_ALLOW_BUSY; exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$C" "$B" "$REG" --locked; fi
[[ -e $C ]] && { echo exists; exit 2; }
mkdir -p "$C"; cd /
src=$(cat "$T/$B/source.sha"); echo "$src" > "$C/source.sha"; cp "$T/$B/executables.sha256" "$C/"
[[ -z "$(git -C $T/src/wt/$WT diff "$src" HEAD -- src cmake CMakeLists.txt)" ]] || { echo "src changed since build"; exit 3; }
(cd "$T/$B/bin" && sha256sum -c --quiet ../executables.sha256)
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1 RELION_BIN=$T/$B/bin
i=0
for R in $REG; do
  if (( i % 2 == 0 )); then order="off on"; else order="on off"; fi; i=$((i+1))
  for arm in $order; do
    for v in ${!RELION_@}; do [[ $v == RELION_BIN ]] || unset "$v"; done
    export RELION_BIN=$T/$B/bin
    if [[ $arm == off ]]; then
      if [[ -n $OFF_BUILD ]]; then export RELION_BIN=$T/$OFF_BUILD/bin; echo "OFF_BUILD=$OFF_BUILD $(cat $T/$OFF_BUILD/source.sha)" > "$C/off_env.txt"
      else export "$OFF_ENV"; echo "$OFF_ENV" > "$C/off_env.txt"; fi
    fi
    mkdir -p "$C/$R/$arm/tmp"
    TMPDIR=$C/$R/$arm/tmp OUTDIR=$C/$R/$arm bash $T/fixtures/regimes/$R.sh > "$C/$R/$arm/regime.log" 2>&1
    grep -q "EXIT_CODE 0" "$C/$R/$arm/regime.log"
    echo "$R $arm $(grep WALL_SECONDS $C/$R/$arm/regime.log)"
  done
  python3 $T/tools/compare_runs.py "$C/$R/off/run_it001_data.star" "$C/$R/on/run_it001_data.star" \
      --mapA "$C/$R/off/run_it001_class001.mrc" --mapB "$C/$R/on/run_it001_class001.mrc" --json "$C/$R/compare.json" > "$C/$R/compare.txt"
  find "$C/$R" -name '*.mrc' -delete
done
python3 "$T/src/wt/$WT/tests/q5b_parity_score.py" "$C" $REG | tee "$C/parity.md"
