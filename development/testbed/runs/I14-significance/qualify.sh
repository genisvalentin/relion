#!/usr/bin/env bash
# Must start with clean wp/I14-significance at 857f12cf.
set -euo pipefail
cd /opt/relion-opt-tools/testbed
T=$PWD; S=$T/src/wt/I14-significance; R=$T/runs/I14-significance; B=$T/builds/I14-significance
lock=/tmp/relion-opt-build-or-bench.lock
P=$S/src/acc/acc_ml_optimiser_impl.h
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} TMPDIR=$R
[[ $(git -C "$S" branch --show-current) == wp/I14-significance ]]
[[ $(git -C "$S" rev-parse --short HEAD) == 857f12cf ]]
[[ -z $(git -C "$S" status --porcelain) ]]
rc=0
bash "$R/diagnostic.sh" red > "$R/red.log" 2>&1 || rc=$?
printf 'RED_EXIT=%s\n' "$rc"
[[ $rc == 1 ]]
for case in normal single no-over; do grep -E "^FAIL $case I14 pass=0 cc=0 .* threshold=nan$" "$R/red.log"; done
cmp -s "$R/red/original.h" "$P"
[[ -z $(git -C "$S" status --porcelain) ]]
# Keep the uninstrumented control, compiled from the same source/build configuration.
flock "$lock" cmake --build "$B/diag" --parallel 6 --target refine > "$R/plain-baseline-build.log" 2>&1
mkdir -p "$B/baseline/bin"
cp "$B/diag/bin/relion_refine" "$B/baseline/bin/relion_refine"
if strings "$B/baseline/bin/relion_refine" | grep -F 'I14 pass='; then exit 2; fi
# The coarse non-CC branch publishes a mask, not a scalar cutoff. Only CC/fine override zero.
python3 - "$P" <<'PATCH'
from pathlib import Path
import sys
p = Path(sys.argv[1]); old = p.read_text()
needle = '\tXFLOAT my_significant_weight;'
assert old.count(needle) == 1
p.write_text(old.replace(needle, '\t// Non-CC coarse selection is carried by Mcoarse_significant, not this scalar.\n'
                        '\t// The fine pass computes its own cutoff before weighted sums.\n'
                        '\tXFLOAT my_significant_weight = 0.;'))
PATCH
git -C "$S" diff --check
bash "$R/diagnostic.sh" green > "$R/green.log" 2>&1
printf 'GREEN_EXIT=0\n'
# Rebuild against the restored, uninstrumented source; verify both executables.
flock "$lock" cmake --build "$B/diag" --parallel 6 --target refine refine_mpi > "$R/plain-fixed-build.log" 2>&1
mkdir -p "$B/bin"
cp "$B/diag/bin/relion_refine" "$B/diag/bin/relion_refine_mpi" "$B/bin/"
for exe in "$B/baseline/bin/relion_refine" "$B/bin/relion_refine" "$B/bin/relion_refine_mpi"; do
  if strings "$exe" | grep -F 'I14 pass='; then exit 2; fi
  /opt/cuda/current/bin/cuobjdump --list-elf "$exe" > "$R/$(basename "$(dirname "$(dirname "$exe")")")-$(basename "$exe").cubins.txt"
  grep -q sm_89 "$R/$(basename "$(dirname "$(dirname "$exe")")")-$(basename "$exe").cubins.txt"
  "$exe" --version
  sha256sum "$exe"
done
export NTHREADS=4 RELION_EXE=relion_refine
unset EXTRA_FLAGS LAUNCH RELION_D2C_IMPL RELION_D2C_CFG RELION_D2C_KSPLIT RELION_D2C_CHECK RELION_D2C_DBG RELION_D2C_VERBOSE RELION_ACC_SERIAL RELION_A1_CHECK RELION_A1_FP32 RELION_Q5_COARSE_WORKSPACE
for case in G3 L5 cc single; do
  SUBSET=sub1000; regime=$case; EXTRA_FLAGS=
  case "$case" in
    cc) regime=G3; SUBSET=sub200; EXTRA_FLAGS=--firstiter_cc ;;
    single) regime=G3; SUBSET=sub200; EXTRA_FLAGS='--sigma_ang 0.0001 --offset_range 0' ;;
  esac
  export SUBSET EXTRA_FLAGS
  for which in baseline fixed; do
    export OUTDIR=$R/L2/$case/$which RELION_BIN=$B/bin
    if [[ $which == baseline ]]; then RELION_BIN=$B/baseline/bin; fi
    mkdir -p "$OUTDIR"
    flock "$lock" "$T/gpu_lock.sh" bash "$T/fixtures/regimes/$regime.sh" > "$OUTDIR/run.log" 2> "$OUTDIR/run.err"
    grep -Fxq 'EXIT_CODE 0' "$OUTDIR/run.log"
    grep -Fqi 'GPU' "$OUTDIR/run.log"
    test -s "$OUTDIR/run_it001_data.star"
    test -s "$OUTDIR/run_it001_class001.mrc"
  done
done
flock "$lock" python3 "$R/score.py" "$T" > "$R/L2/summary.json"
printf 'L2_EXIT=0\n'
git -C "$S" diff --check
