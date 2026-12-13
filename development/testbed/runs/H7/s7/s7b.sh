#!/bin/bash
# H7-S7 slice b: build builds/H7S7 @ HEAD of wp/H7-s7, L2 parity (slice b off vs on, slice a on in both), then
# FIX-BG-L3 timing at --j 8 (base = slice b off, cand = slice b on; ABBA) plus slice-b arms at --j 12, gated.
set -u
T=/opt/relion-opt-tools/testbed; S=$T/runs/H7/s7
cd $T && bash runs/X10/wp/build_wp.sh H7S7 > $S/build_H7S7b.out 2>&1; echo "build exit=$? $(tail -1 $S/build_H7S7b.out)"
grep -q BUILD_OK $S/build_H7S7b.out || { grep -m5 -B2 -A4 " error" $T/builds/H7S7/build.log; exit 5; }
O=$S/l2b BASE_E="RELION_H7_S7_EVPTSZ=0 RELION_H7_S7_D2H=0" CAND_E="RELION_H7_S7_RESIZE=2 RELION_H7_S7_DOT=2" bash $S/l2.sh
OFF="RELION_H7_S7_EVPTSZ=0,RELION_H7_S7_D2H=0"
B=H7S7 O=$S/ab8b ARMS="base-1:NTHREADS=8,$OFF cand-1:NTHREADS=8 cand-j12-1:NTHREADS=12 cand-j12-2:NTHREADS=12 cand-2:NTHREADS=8 base-2:NTHREADS=8,$OFF" bash $S/jscale.sh
echo S7B_DONE
