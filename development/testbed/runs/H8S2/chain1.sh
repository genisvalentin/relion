#!/bin/bash
# H8-S2 chain 1: (1) traced census of INT7 at --j 16 (turns default) for the per-process scaling question;
# (2) build builds/H8S2 (allocator lock statistics, exact); (3) untimed lock-statistics runs at j8 and j16.
set -u
T=/opt/relion-opt-tools/testbed
export SQLITE_TMPDIR=$T/runs/tmp
cd $T/runs/H10
echo "== census j16 $(date +%T)"
B=INT7 NTHREADS=16 O=$T/runs/H10/census16 bash census.sh > census16.out 2>&1
tail -3 census16.out
python3 gpu_busy.py census16/prof_r1.sqlite 11 20 > census16_busy.out 2>&1; tail -12 census16_busy.out
python3 api_mix.py census16/prof_r1.sqlite 11 20 14 > census16_api.out 2>&1; cat census16_api.out
python3 kern_mix.py census16/prof_r1.sqlite 11 13 12 > census16_kern.out 2>&1; head -14 census16_kern.out
rm -f census16/prof_r1.sqlite census16/prof_r1.nsys-rep
echo "== build H8S2 $(date +%T)"
bash $T/runs/X10/wp/build_wp.sh H8S2 > $T/runs/H8S2/build.out 2>&1; tail -2 $T/runs/H8S2/build.out
echo "== lockstats $(date +%T)"
cd $T/runs/H8S2
GATES=0 B=H8S2 O=$T/runs/H8S2/ls ARMS="ls8:NTHREADS=8,RELION_H8_LOCKSTATS=1,RELION_STAGE_TIMERS=1 ls16:NTHREADS=16,RELION_H8_LOCKSTATS=1,RELION_STAGE_TIMERS=1" bash $T/runs/H10/ab.sh > ls.out 2>&1
sed -n '/^arm /,$p' ls.out | head -4
for a in ls8 ls16; do echo "-- $a"; grep -a "H8_LOCKSTATS" ls/$a/run.log; grep -a "STAGE accDoExpectationOneParticle\|STAGE getFourier\|STAGE storeWeighted\|STAGE getAllSquared\|STAGE convertToWeights" ls/$a/run.log; done
echo "CHAIN1_DONE $(date +%T)"
