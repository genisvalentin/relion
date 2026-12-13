#!/bin/bash
# H7-S7 slice a timing at the operating point --j 8 (same binary builds/H7S7 @ 0772eac7), FIX-BG-L3, gated:
#   base  = original host paths (RELION_H7_S7_ASSIGN=0 RELION_H7_S7_RESIZE=0 RELION_H7_S7_DOT=0)
#   cand  = slice a defaults
#   yield = slice a + RELION_H7_SCHED=yield (host wait policy)
# Order base, cand, yield, yield, cand, base. Then the L2 run-to-run floors of G3 and RE2 (base env, twice).
set -u
T=/opt/relion-opt-tools/testbed; S=$T/runs/H7/s7
OFF="RELION_H7_S7_ASSIGN=0,RELION_H7_S7_RESIZE=0,RELION_H7_S7_DOT=0"
B=H7S7 O=$S/ab8 ARMS="base-1:NTHREADS=8,$OFF cand-1:NTHREADS=8 cand-yield-1:NTHREADS=8,RELION_H7_SCHED=yield cand-yield-2:NTHREADS=8,RELION_H7_SCHED=yield cand-2:NTHREADS=8 base-2:NTHREADS=8,$OFF" bash $S/jscale.sh
for R in G3 RE2; do
  B=H7S7 bash $T/runs/H7/s6/floor.sh $R RELION_H7_S7_ASSIGN=0 RELION_H7_S7_RESIZE=0 RELION_H7_S7_DOT=0
  mkdir -p $S/l2floor; rm -rf $S/l2floor/$R; mv $T/runs/H7/s6/l2floor/$R $S/l2floor/$R
  bash $T/tools/clean_run.sh $S/l2floor/$R/r1 $S/l2floor/$R/r2 > /dev/null
done
echo AB8_DONE
