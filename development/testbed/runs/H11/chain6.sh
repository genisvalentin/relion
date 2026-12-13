#!/bin/bash
# chain 6: one diagnostic BG L3 run on builds/H11 with RELION_MSTEP_TIMERS=1 (serial phases + E-step set-up/teardown
# split per rank) and RELION_STAGE_TIMERS=1 (per-stage thread time) at the arm given by ARM_ENV (default j8).
# Untimed diagnostic (GATES=0): measures job-boundary idle time (tails + gaps) against worker busy time.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H11
E=${ARM_ENV:-NTHREADS=8}
GATES=0 B=H11 O=$T/runs/H11/mstep ARMS="tim:$E,RELION_MSTEP_TIMERS=1,RELION_STAGE_TIMERS=1" bash $T/runs/H10/ab.sh > mstep.out 2>&1
sed -n '/^arm /,$p' mstep.out | head -4
for r in 0 1 2; do
  echo "-- rank $r"
  grep -a "^MSTEP rank=$r " mstep/tim/run.log | awk '{w=0; for(i=1;i<=NF;i++) if($i=="wall_s") w=$(i+1); print w, $0}' | sort -g -r | head -45 | cut -d' ' -f2- | cut -c1-110
done
echo "-- STAGE_TIMERS (follower blocks)"
grep -a -A40 "STAGE_TIMERS" mstep/tim/run.log | grep -a -v "^--$" | head -120 | cut -c1-150
echo "CHAIN6_DONE $(date +%T)"
