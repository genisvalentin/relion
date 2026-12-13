#!/bin/bash
# Final Q5 timing: interleaved INT-bench vs Q5-bench for L5/L4/G3 at j8 and j4.
set -uo pipefail
cd /opt/relion-opt-tools/testbed
OUT=/opt/relion-opt-tools/testbed/runs/Q5/final-timing
mkdir -p "$OUT"
for NT in 8 4; do
  for R in L5 L4 G3; do
    ./tools/time_regime_q5.sh "$R" "$NT" "$OUT" 3 2>&1 | tail -1
  done
done
echo "ALL TIMING DONE"
