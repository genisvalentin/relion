#!/bin/bash
# time_regime.sh <regime> <nthreads> <outdir_prefix> <reps>
# Interleaves INT-bench and Q5-bench runs, extracting E-step seconds.
# Prints median/IQR per build.
set -euo pipefail
REGIME="$1"
NTHREADS="$2"
PREFIX="$3"
REPS="${4:-3}"
cd /opt/relion-opt-tools/testbed

run_one() {
  local build="$1" out="$2"
  mkdir -p "$out"
  RELION_BIN="/opt/relion-opt-tools/testbed/builds/$build/bin" OUTDIR="$out" NTHREADS="$NTHREADS" \
    ./gpu_lock.sh bash "fixtures/regimes/$REGIME.sh" > "$out/run.log" 2> "$out/run.err" || true
  grep -E "expectation\s*:" "$out/run.log" | tail -1 | grep -oE '[0-9]+\.[0-9]+' | head -1
}

INT_vals=()
Q5_vals=()
for i in $(seq 1 "$REPS"); do
  INT_vals+=("$(run_one INT-bench "$PREFIX/INT-$REGIME-j$NTHREADS-r$i")")
  Q5_vals+=("$(run_one Q5-bench "$PREFIX/Q5-$REGIME-j$NTHREADS-r$i")")
done

echo "INT-bench $REGIME j$NTHREADS: ${INT_vals[*]}"
echo "Q5-bench  $REGIME j$NTHREADS: ${Q5_vals[*]}"
python3 - "$REGIME" "$NTHREADS" "${INT_vals[*]}" "${Q5_vals[*]}" << 'EOF'
import sys, statistics
regime, nt, ints, q5s = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
intv = [float(x) for x in ints.split()]
q5v = [float(x) for x in q5s.split()]
def med(v): return statistics.median(v)
def iqr(v):
    v = sorted(v); n = len(v)
    import math
    q1 = v[n//4]; q3 = v[(3*n)//4]
    return q3 - q1
print(f"{regime} j{nt}: INT median={med(intv):.4f} iqr={iqr(intv):.4f}  Q5 median={med(q5v):.4f} iqr={iqr(q5v):.4f}  speedup={(med(intv)/med(q5v)-1)*100:+.1f}%")
EOF
