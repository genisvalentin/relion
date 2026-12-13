#!/bin/bash
# H11 chain 5: build builds/H11 (= opt/int8 + H8-S3 per-thread reservation 32 MB + H11-S1 leader sleep-poll), then a
# same-session --j scan with both host wait policies (s = CUDA default spin, b = RELION_H7_SCHED=block).
# base8 = upstream reservation (RELION_GPU_THREAD_OVERHEAD_MB=200) + blocking leader receive at j8, i.e. today's head
# behaviour on the same binary.
set -u
T=/opt/relion-opt-tools/testbed
mkdir -p $T/runs/H11; cd $T/runs/H11
echo "== build $(date +%T)"
bash $T/runs/X10/wp/build_wp.sh H11 > build.out 2>&1; tail -1 build.out
grep -q BUILD_OK build.out || { echo BUILD_FAILED; grep -m5 -B2 -A8 " error" $T/builds/H11/build.log | head -60; exit 1; }
echo "== jscan $(date +%T)"
OLD="RELION_GPU_THREAD_OVERHEAD_MB=200,RELION_H11_LEADER_SLEEP=0"
B=H11 O=$T/runs/H11/js ARMS="base8:NTHREADS=8,$OLD cand-s8:NTHREADS=8 cand-b16:NTHREADS=16,RELION_H7_SCHED=block cand-s16:NTHREADS=16 cand-b12:NTHREADS=12,RELION_H7_SCHED=block cand-s12:NTHREADS=12 cand-b8:NTHREADS=8,RELION_H7_SCHED=block base8-2:NTHREADS=8,$OLD" bash $T/runs/H10/ab.sh > js.out 2>&1
sed -n '/^arm /,$p' js.out | head -40
for a in base8 cand-s8 cand-b16 cand-s16 cand-b12 cand-s12 cand-b8 base8-2; do
  echo "-- $a $(grep -a 'A2_STATS' js/$a/run.log | sed 's/.*particles_batched=\([0-9]*\).*fallback{\(.*\)}.*/batched=\1 fb{\2}/' | cut -c1-120 | tr '\n' ' ')"
done
echo "CHAIN5_DONE $(date +%T)"
