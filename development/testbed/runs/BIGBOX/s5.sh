#!/usr/bin/env bash
set -uo pipefail
R=/opt/relion-opt-tools/testbed/runs/BIGBOX; O=$R/s5
bash $R/build_bb.sh 2>&1 | tail -2; grep -i -B2 -A6 " error" /opt/relion-opt-tools/testbed/builds/BB/build.log | head -30
for rep in 1 2; do
  bash $R/replay.sh $O/off-$rep BB plain RELION_BB4_FINE_TILED=0
  bash $R/replay.sh $O/on-$rep BB plain
done
echo S5_DONE
