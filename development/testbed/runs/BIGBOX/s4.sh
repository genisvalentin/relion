#!/usr/bin/env bash
set -uo pipefail
R=/opt/relion-opt-tools/testbed/runs/BIGBOX; O=$R/s4
bash $R/build_bb.sh 2>&1 | tail -2; grep -i -B2 -A6 " error" /opt/relion-opt-tools/testbed/builds/BB/build.log | head -30
for rep in 1 2; do
  bash $R/replay.sh $O/off-$rep BB plain RELION_BB7_BPAGG=0
  bash $R/replay.sh $O/on-$rep BB plain
done
bash $R/replay.sh $O/nsys BB nsys
echo S4_DONE
