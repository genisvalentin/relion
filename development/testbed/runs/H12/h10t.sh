#!/bin/bash
# H12 env screen 3 (builds/$B, default H7S10 = opt/int10): H10 GPU turns in EVERY iteration (RELION_H10_TURNS=2,
# descending order) instead of local-search iterations only (default 3), at --j 8/12/16. With turns one follower uses
# the GPU (and the host) at a time; the question is whether the broad iteration 2 (GPU-bound) and the global iterations
# (both followers busy, ~70% GPU) gain once a follower may use more threads during its turn. Same binary, gated, cleaned.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
B=${B:-H7S10} O=$T/runs/H12/h10t ARMS="cand-def8:NTHREADS=8 cand-t2-8:NTHREADS=8,RELION_H10_TURNS=2 cand-t2-12:NTHREADS=12,RELION_H10_TURNS=2 cand-t2-16:NTHREADS=16,RELION_H10_TURNS=2 cand-def12:NTHREADS=12 cand-def8-2:NTHREADS=8" bash $T/runs/H10/ab.sh > h10t.out 2>&1
sed -n '/^arm /,$p' h10t.out | grep -v "^run \|grid=match" | head -12
echo H10T_DONE
