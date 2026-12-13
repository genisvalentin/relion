#!/usr/bin/env bash
set -uo pipefail
R=/opt/relion-opt-tools/testbed/runs/BIGBOX; O=$R/s3
bash $R/build_bb.sh 2>&1 | tail -2; grep -i -B2 -A6 " error" /opt/relion-opt-tools/testbed/builds/BB/build.log | head -30
B="RELION_BB5_PINNED=0 RELION_BB6_AFFINITY=0"
for rep in 1 2; do
  bash $R/replay.sh $O/base-$rep BB plain $B
  bash $R/replay.sh $O/bb5-$rep BB plain RELION_BB6_AFFINITY=0
  bash $R/replay.sh $O/bb6-$rep BB plain RELION_BB5_PINNED=0
  bash $R/replay.sh $O/all-$rep BB plain
done
bash $R/replay.sh $O/all-t BB timers
echo S3_DONE
