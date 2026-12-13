#!/bin/bash
# H7-S9 chain 3: build builds/H7S9; L2 parity (RELION_H7_S9_H2D=0 vs on; same bytes -> poses identical);
# FIX-BG-L3 ABBA at j8 for slice a, plus the empty-launch pad screen (RELION_H7_EMPTYPAD=20/40 on top of slice a).
set -u
T=/opt/relion-opt-tools/testbed
export SQLITE_TMPDIR=$T/runs/tmp
mkdir -p $T/runs/H7S9; cd $T/runs/H7S9
echo "== build $(date +%T)"
bash $T/runs/X10/wp/build_wp.sh H7S9 > build.out 2>&1; tail -2 build.out
grep -q BUILD_OK build.out || { echo BUILD_FAILED; grep -m5 -B2 -A8 " error" $T/builds/H7S9/build.log | head -60; exit 1; }
echo "== L2 $(date +%T)"
B=H7S9 O=$T/runs/H7S9/l2b BASE_E="RELION_H7_S9_H2D=0" CAND_E="RELION_H7_S9_H2D=1" REGIMES="L5 G3" bash $T/runs/H7/s8/l2.sh > l2b.out 2>&1
grep -a "POSE_IDENTICAL\|WALL\|differ  *[1-9]" l2b.out
echo "== L3 $(date +%T)"
B=H7S9 O=$T/runs/H7S9/l3b ARMS="base-1:NTHREADS=8,RELION_H7_S9_H2D=0 cand-1:NTHREADS=8 pad20-1:NTHREADS=8,RELION_H7_EMPTYPAD=20 cand-2:NTHREADS=8 base-2:NTHREADS=8,RELION_H7_S9_H2D=0 pad40-1:NTHREADS=8,RELION_H7_EMPTYPAD=40" bash $T/runs/H10/ab.sh > l3b.out 2>&1
sed -n '/^arm /,$p' l3b.out | head -24
echo "CHAIN3_DONE $(date +%T)"
bash $T/tools/clean_run.sh $T/runs/H7S9/l3 $T/runs/H7S9/l3b $T/runs/H7S9/l2 $T/runs/H7S9/l2b > clean.out 2>&1; tail -1 clean.out
