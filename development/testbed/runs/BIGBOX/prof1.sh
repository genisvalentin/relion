#!/usr/bin/env bash
set -uo pipefail
R=/opt/relion-opt-tools/testbed/runs/BIGBOX
until grep -q CKPT_DONE $R/ckpt.out 2>/dev/null; do sleep 20; done
bash $R/build_bb.sh 2>&1 | tail -3
bash $R/replay.sh $R/prof/bb-timers BB timers
bash $R/replay.sh $R/prof/inta-nsys INTA nsys
bash $R/replay.sh $R/prof/inta-plain INTA plain
echo PROF_DONE
