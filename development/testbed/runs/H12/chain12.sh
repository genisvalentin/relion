#!/bin/bash
# chain 12 (H13 on opt/int10: BP8 orientation-split policy, coarse ksplit cap 16, FD3 grouped fine diff2 jobs;
# builds/H13 from src/wt/H13 @ wp/H13): L2 parity L5/G3/RE2 with the FD3 bitwise check (cand = RELION_H13_FD3=2: the
# upstream job division + FD1 kernel also run on a copy of the scores, every score compared, abort on any difference;
# base = RELION_H13_FD3=0), then FD3 mode 1 vs 0, then the BG L3 same-binary A/B (base = all three H13 changes off).
# ab.sh gates cand* vs the pinned v1 baseline and cleans.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
grep -q BUILD_OK build_h13.out || { echo "NO BUILD"; exit 1; }
for M in 2 1; do
  echo "== L2 FD3 mode $M $(date +%T)"
  O=$T/runs/H12/h13l2m$M B=H13 BASE_E="RELION_H13_FD3=0" CAND_E="RELION_H13_FD3=$M" bash $T/runs/H7/s8/l2.sh > h13l2m$M.out 2>&1
  cut -c1-400 h13l2m$M.out | grep -v "differ      0"
  for R in L5 G3 RE2; do
    echo "-- $R: $(grep -a -c 'FD3_CHECK ok' h13l2m$M/$R/cand/regime.log) check lines, last: $(grep -a 'FD3_CHECK' h13l2m$M/$R/cand/regime.log | tail -1)"
  done
  if grep -a -q "MISMATCH" h13l2m$M/*/cand/regime.log; then grep -a -m3 MISMATCH h13l2m$M/*/cand/regime.log; echo CHECK_MISMATCH; exit 1; fi
  grep -q "S8_L2_DONE" h13l2m$M.out || { echo L2_INCOMPLETE; exit 1; }
  grep -a -q "EXIT_CODE [1-9]" h13l2m$M.out && { echo L2_RUN_FAILED; exit 1; }
done
echo "== A/B $(date +%T)"
OFF="RELION_H13_BP8POLICY=0,RELION_H13_KSPLIT_CAP=0,RELION_H13_FD3=0"
B=H13 O=$T/runs/H12/h13ab ARMS="base8:NTHREADS=8,$OFF cand8:NTHREADS=8 cand8-nofd3:NTHREADS=8,RELION_H13_FD3=0 cand8-c32:NTHREADS=8,RELION_H13_FD3_CHUNK=32 cand12:NTHREADS=12 cand8-2:NTHREADS=8 base8-2:NTHREADS=8,$OFF" bash $T/runs/H10/ab.sh > h13ab.out 2>&1
sed -n '/^arm /,$p' h13ab.out | grep -v "^run \|grid=match" | head -30
echo "CHAIN12_DONE $(date +%T)"
