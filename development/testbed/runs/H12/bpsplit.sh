#!/bin/bash
# H12 env screen 2 (builds/H7S10 = opt/int10): BP8 orientation ranges (RELION_BP8_SPLIT; default min(4, 600/pixel blocks)
# = 4 on BG) with and without the coarse split cap RELION_D2C_KSPLIT=16. Same binary, gated, cleaned by ab.sh.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
B=H7S10 O=$T/runs/H12/bpsplit ARMS="cand-def:NTHREADS=8 cand-bp1:NTHREADS=8,RELION_BP8_SPLIT=1 cand-ks16bp1:NTHREADS=8,RELION_D2C_KSPLIT=16,RELION_BP8_SPLIT=1 cand-ks16bp2:NTHREADS=8,RELION_D2C_KSPLIT=16,RELION_BP8_SPLIT=2 cand-ks16bp1-2:NTHREADS=8,RELION_D2C_KSPLIT=16,RELION_BP8_SPLIT=1 cand-def-2:NTHREADS=8" bash $T/runs/H10/ab.sh > bpsplit.out 2>&1
sed -n '/^arm /,$p' bpsplit.out | grep -v "^run \|grid=match" | head -12
echo BPSPLIT_DONE
