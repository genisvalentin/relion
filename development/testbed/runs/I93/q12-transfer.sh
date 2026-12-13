#!/usr/bin/env bash
# I92 step 2 / I93 Phase 6 (L3-TRANSFER): full final-map transfer of the I93 completion candidate (builds/$B, source sha
# $SHA) on both registered specimens, n3/j4 as the opt/int13 record; then L3-MBRIB v3 (one run, runs/I66/l3.py) gated against
# the v3 native control and opt/int22 (q7). Not a paired speed comparison. Owner session only.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
O=$(realpath -m "${1:?fresh result directory required}")
B=${B:?build}; SHA=${SHA:?source sha}
[[ ! -e $O && $(< "$T/builds/$B/source.sha") == $SHA ]]
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
mkdir -p "$O"
(cd "$T/builds/$B" && cat source.sha && sha256sum -c executables.sha256) > "$O/build.txt"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export OPENBLAS_NUM_THREADS=1 NTHREADS=4 NRANKS=3 PAD=1
unset GPU_LOCK_ALLOW_BUSY EXTRA_FLAGS RANK_WRAPPER INI_HIGH CUDA_MPS_PIPE_DIRECTORY
for v in ${!RELION_@}; do unset "$v"; done
export RELION_BIN="$T/builds/$B/bin"
for specimen in TRPV5 RIB; do
  D=$O/$specimen
  if [[ $specimen == TRPV5 ]]; then
    dataset=$T/datasets/EMPIAR-10256; run=$T/fixtures/TRPV5-50K.sh; stack=subset50k.mrcs
    ref=$T/runs/BacklogReview-20261206/H6-opt-int12-transfer/run; angpix=1.059
    [[ $(< "$ref/../source.sha") == 3b93b77b6fbde30b6d4094e4713757ed7853a2e7 ]]
  else
    dataset=$T/datasets/EMPIAR-10028/30k; run=$T/fixtures/RIB30K.sh; stack=subset.mrcs
    ref=$T/runs/EMPIAR-10028/baseline-30k-r1; angpix=1.34
    grep -Fq -- "--i $ref/subset.star --ref reference.mrc --firstiter_cc --ini_high 60" "$ref/command.sh"
  fi
  test -s "$dataset/$stack"
  test -s "$ref/pp/postprocess.star"
  grep -Fq -- "--mask $dataset/mask.mrc" "$ref/pp/postprocess.star"
  grep -Fq -- "--angpix $angpix --auto_bfac --autob_lowres 10" "$ref/pp/postprocess.star"
  mkdir -p "$D/run"
  cp "$run" "$D/recipe.sh"
  cp "$T/builds/$B/source.sha" "$D/source.sha"
  export OUTDIR="$D/run"
  {
    exec 8<>/tmp/relion-opt-build-or-bench.lock
    flock -x 8
    if [[ $specimen == TRPV5 ]]; then
      (cd "$dataset" && sha256sum -c reference.sha256 subset50k.sha256 subset50k-star.sha256) > "$D/input-receipt.txt"
    else
      (cd "$dataset" && sha256sum -c reference.sha256 "$ref/converted-star.sha256") > "$D/input-receipt.txt"
    fi
    "$T/gpu_lock.sh" bash -c 'bash "$1/tools/runmon.sh" "$2/runmon.csv" "$$" "$3" & mon=$!; trap "kill $mon 2>/dev/null || true" EXIT; bash "$2/recipe.sh"' _ "$T" "$D" "$dataset/$stack" > "$D/run.log" 2>&1
  }
  grep -qx 'EXIT_CODE 0' "$D/run.log"
  for half in 1 2; do test -s "$D/run/run_half${half}_class001_unfil.mrc"; done
  mkdir "$D/run/pp"
  /opt/relion-opt-tools/relion-fixed/bin/relion_postprocess --mask "$dataset/mask.mrc" --i "$D/run/run_half1_class001_unfil.mrc" --o "$D/run/pp/postprocess" --angpix "$angpix" --auto_bfac --autob_lowres 10 > "$D/postprocess.log" 2>&1
  python3 "$T/tools/fsc_metrics.py" --gate "$ref" "$D/run" | tee "$D/gate.txt"
  python3 "$T/tools/refine_report.py" table "$D" --md "$D/iterations.md" --json "$D/iterations.json" >/dev/null
  python3 "$T/tools/refine_report.py" fsc "reference=$ref@final" "$B=$D@final" --svg "$D/fsc.svg" --md "$D/fsc.md" --diff >/dev/null
  python3 - "$D" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); (p/'deleted_files.txt').write_text(''.join(f'{f}\n' for f in sorted(p.rglob('run_it*.mrc'))))
PY
  bash "$T/tools/clean_run.sh" "$D"
  grep -Fq '0.10 A=PASS' "$D/gate.txt"
  grep -E '^(EXIT_CODE|WALL_SECONDS)' "$D/run.log"
  grep -h "I93_\|I93:" "$D/run.log" | sort | uniq -c | head -12 || true
  echo "TRANSFER_COMPLETE $specimen"
done
cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
unset NTHREADS NRANKS PAD OUTDIR RELION_BIN
# the bench lock is still held on fd 8 (taken in the specimen loop)
rc=0; ./gpu_lock.sh python3 -u runs/I66/l3.py "$O/mbrib" --build "$B" || rc=$?; echo rc_l3=$rc
rc=0; python3 runs/I62/gate_mb.py "$O/mbrib" --json "$O/mbrib-gates.json" || rc=$?; echo rc_gate_native=$rc
rc=0; python3 runs/I62/gate_mb.py --control runs/I93/q7-mbrib "$O/mbrib" --json "$O/mbrib-gates-vs-int22.json" || rc=$?; echo rc_gate_int22=$rc
grep -h "I93_\|I93:" "$O/mbrib/run.log" 2>/dev/null | sort | uniq -c | head -12 || true
echo QUEUE_I93_Q12_DONE
