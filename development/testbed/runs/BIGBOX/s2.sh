#!/usr/bin/env bash
set -uo pipefail
R=/opt/relion-opt-tools/testbed/runs/BIGBOX
bash $R/build_bb.sh 2>&1 | tail -2; grep -i -B2 -A6 " error" /opt/relion-opt-tools/testbed/builds/BB/build.log | head -30
bash $R/replay.sh $R/s2/b4off-1 BB plain RELION_BB4_FINE_TILED=0
bash $R/replay.sh $R/s2/b4on-1 BB plain
bash $R/replay.sh $R/s2/b4on-t BB timers
bash $R/replay.sh $R/s2/b4on-2 BB plain
bash $R/replay.sh $R/s2/b4off-2 BB plain RELION_BB4_FINE_TILED=0
echo S2_DONE
