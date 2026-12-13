#!/usr/bin/env bash
set -uo pipefail
R=/opt/relion-opt-tools/testbed/runs/BIGBOX
rm -rf $R/prof; mkdir -p $R/prof
bash $R/build_bb.sh 2>&1 | tail -2
bash $R/replay.sh $R/prof/bb-timers BB timers
bash $R/replay.sh $R/prof/bb-plain BB plain
bash $R/replay.sh $R/prof/bb-nsys BB nsys
echo PROF_DONE
