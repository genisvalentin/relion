#!/bin/bash
# H12 env screen 4 (builds/$B, default H7S10 = opt/int10): follower job size (--pool, fixture POOL, default 30) at
# --j 8/12/16. Threads take particles of one job dynamically and the job ends when its last particle ends, so idle
# threads at every job tail leave the GPU-bound local loop with fewer streams; the tail grows with --j (30/16 = 1.9
# particles per thread). If larger jobs help, the follow-up is a code default (job size scaled with nr_threads), not
# a flag. Same binary, gated, cleaned.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
B=${B:-H7S10} O=$T/runs/H12/pool ARMS="cand-p30-8:NTHREADS=8 cand-p60-8:NTHREADS=8,POOL=60 cand-p120-8:NTHREADS=8,POOL=120 cand-p120-12:NTHREADS=12,POOL=120 cand-p120-16:NTHREADS=16,POOL=120 cand-p30-8-2:NTHREADS=8" bash $T/runs/H10/ab.sh > pool.out 2>&1
sed -n '/^arm /,$p' pool.out | grep -v "^run \|grid=match" | head -12
echo POOL_DONE
