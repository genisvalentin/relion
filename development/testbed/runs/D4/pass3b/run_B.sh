#!/bin/bash
# B: pass 3 in local searches: L5 (local, needs ALLOW_NONAUTO) and G3 (global) on builds/D4P3c.
# Arms: two head (builds/D4) for the head-vs-head nondeterministic columns, off (D4P3c, env unset), on, on+dump.
set -e
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4P3/tests; O=$T/runs/D4/pass3b/B
for R in L5 G3; do
  mkdir -p $O/$R.dump
  bash $S/a2_runs.sh $O/$R "$R" 1 d4a@builds/D4 d4b@builds/D4 off@builds/D4P3c \
    on@builds/D4P3c:RELION_D4_PASS3=1,RELION_D4_PASS3_ALLOW_NONAUTO=1 \
    ondump@builds/D4P3c:RELION_D4_PASS3=1,RELION_D4_PASS3_ALLOW_NONAUTO=1,RELION_D4_PASS3_DUMP=$O/$R.dump,RELION_D4_PASS3_DUMP_N=3
done
echo B_DONE
