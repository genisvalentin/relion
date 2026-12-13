#!/usr/bin/env bash
set -uo pipefail
R=/opt/relion-opt-tools/testbed/runs/BIGBOX
OFF="RELION_BB1_CULL=0 RELION_BB2_DLL_CACHE=0 RELION_BB3_SPARSE=0"
bash $R/build_bb.sh 2>&1 | tail -2; grep -i -B2 -A3 " error" /opt/relion-opt-tools/testbed/builds/BB/build.log | head -20
bash $R/replay.sh $R/s1/check BB timers RELION_BB1_CHECK=1
bash $R/replay.sh $R/s1/on-t BB timers
bash $R/replay.sh $R/s1/off-1 BB plain $OFF
bash $R/replay.sh $R/s1/on-1 BB plain
bash $R/replay.sh $R/s1/on-2 BB plain
bash $R/replay.sh $R/s1/off-2 BB plain $OFF
echo S1_DONE
