#!/bin/bash
# H12 coarse split screen (env only, builds/$B = opt/int10): diff2_coarse_v3 in local searches does ~17 M MACs per
# particle on ~144 blocks (split heuristic targets two waves), so per-block prologue, G-group reduction and
# O x T atomics may dominate. Forced pixel splits per (orientation, translation) tile: default (~72 on BG local),
# 32, 16, 8. Same binary; every arm is gated (cand*). Then cleanup (ab.sh).
set -u
T=/opt/relion-opt-tools/testbed; B=${B:-H7S10}
cd $T/runs/H12
B=$B O=$T/runs/H12/ksplit ARMS="cand-def:NTHREADS=8 cand-ks16:NTHREADS=8,RELION_D2C_KSPLIT=16 cand-ks8:NTHREADS=8,RELION_D2C_KSPLIT=8 cand-ks32:NTHREADS=8,RELION_D2C_KSPLIT=32 cand-ks16-2:NTHREADS=8,RELION_D2C_KSPLIT=16 cand-def-2:NTHREADS=8" bash $T/runs/H10/ab.sh > ksplit.out 2>&1
sed -n '/^arm /,$p' ksplit.out | grep -v "^run " | head -30
echo KSPLIT_DONE
