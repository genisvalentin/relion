#!/bin/bash
# H8-S2 chain 2: (1) L2 parity, same binary: base RELION_H8_TCACHE=0 vs cand (cache on); poses compared exactly.
# (2) FIX-BG-L3 timing ABBA at j8 + one j12 pair (ab.sh; cand* arms gated). (3) untimed lock-statistics run (cand, j8).
set -u
T=/opt/relion-opt-tools/testbed
export SQLITE_TMPDIR=$T/runs/tmp
cd $T/runs/H8S2
echo "== L2 $(date +%T)"
B=H8S2 O=$T/runs/H8S2/l2 BASE_E="RELION_H8_TCACHE=0" CAND_E="RELION_H8_LOCKSTATS=1" REGIMES="L5 G3 RE2" bash $T/runs/H7/s8/l2.sh > l2.out 2>&1
cat l2.out
for R in L5 G3 RE2; do grep -a "H8_TCACHE\|H8_LOCKSTATS" l2/$R/cand/regime.log | head -4; done
echo "== L3 $(date +%T)"
B=H8S2 O=$T/runs/H8S2/l3 ARMS="base8-1:NTHREADS=8,RELION_H8_TCACHE=0 cand8-1:NTHREADS=8 cand8-2:NTHREADS=8 base8-2:NTHREADS=8,RELION_H8_TCACHE=0 cand12-1:NTHREADS=12 base12-1:NTHREADS=12,RELION_H8_TCACHE=0" bash $T/runs/H10/ab.sh > l3.out 2>&1
sed -n '/^arm /,$p' l3.out
for a in base8-1 cand8-1 cand12-1 base12-1; do echo "-- $a $(grep -a 'A2_STATS' l3/$a/run.log | head -1 | grep -o 'particles_batched=[0-9]*\|no_proj=[0-9]*\|proj_alloc_fail=[0-9]*' | tr '\n' ' ')"; done
echo "== lockstats $(date +%T)"
GATES=0 B=H8S2 O=$T/runs/H8S2/ls2 ARMS="lsc8:NTHREADS=8,RELION_H8_LOCKSTATS=1,RELION_STAGE_TIMERS=1 lsc12:NTHREADS=12,RELION_H8_LOCKSTATS=1,RELION_STAGE_TIMERS=1" bash $T/runs/H10/ab.sh > ls2.out 2>&1
sed -n '/^arm /,$p' ls2.out | head -4
for a in lsc8 lsc12; do echo "-- $a"; grep -a "H8_LOCKSTATS\|H8_TCACHE" ls2/$a/run.log; grep -a "STAGE accDoExpectationOneParticle" ls2/$a/run.log; done
echo "CHAIN2_DONE $(date +%T)"
