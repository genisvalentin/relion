#!/bin/bash
# chain 8: rebuild builds/H11 (H8-S3 floor 1 GB + checked event creation, H11-S1), nsys census at j8 with the new
# defaults (robustness under a profiler + H12 GPU-timeline shares), then a same-session j8/j12/j16 A/B against the
# same binary with the upstream reservation and blocking leader receive.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H11
echo "== build $(date +%T)"
bash $T/runs/X10/wp/build_wp.sh H11 > build8.out 2>&1; tail -1 build8.out
grep -q BUILD_OK build8.out || { echo BUILD_FAILED; grep -m5 -B2 -A8 " error" $T/builds/H11/build.log | head -60; exit 1; }
echo "== census $(date +%T)"
cd $T/runs/H12 && O=$T/runs/H12/census1g B=H11 bash census.sh > census1g.out 2>&1; head -2 census1g.out; cd $T/runs/H11
echo "== A/B $(date +%T)"
OLD="RELION_GPU_THREAD_OVERHEAD_MB=200,RELION_H11_LEADER_SLEEP=0"
B=H11 O=$T/runs/H11/ab8 ARMS="base8:NTHREADS=8,$OLD cand8:NTHREADS=8 cand16:NTHREADS=16 cand12:NTHREADS=12 cand8-2:NTHREADS=8 base8-2:NTHREADS=8,$OLD" bash $T/runs/H10/ab.sh > ab8.out 2>&1
sed -n '/^arm /,$p' ab8.out | grep -v "^run " | head -24
for a in base8 cand8 cand16 cand12; do
  echo "-- $a $(grep -a 'A2_STATS' ab8/$a/run.log | sed 's/.*particles_batched=\([0-9]*\).*/batched=\1/' | tr '\n' ' ')"
done
echo "CHAIN8_DONE $(date +%T)"
