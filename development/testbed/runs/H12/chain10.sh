#!/bin/bash
# chain 10 (H7-S10 + S10b, builds/H7S10): build; L2 parity L5/G3/RE2 with the bitwise check mode (cand = RELION_H7_S10=2: every
# device-built per-pass/wsum array is compared element by element with the host-built one and the run aborts on any
# difference; base = RELION_H7_S10=0 = upstream uploads) and with mode 1 (no downloads/host arrays), then BG L3 same-binary A/B: j8 base/cand/cand/base + cand
# j12/j16 (thread scaling counts as speed-up, user rule 2026-12-05). ab.sh gates cand* vs the pinned v1 baseline and cleans.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
echo "== build $(date +%T)"
bash $T/runs/X10/wp/build_wp.sh H7S10 > build_s10b.out 2>&1; tail -1 build_s10b.out
grep -q BUILD_OK build_s10b.out || { echo BUILD_FAILED; grep -m5 -B2 -A8 " error" $T/builds/H7S10/build.log | head -60; exit 1; }
for M in 2 1; do
  echo "== L2 mode $M $(date +%T)"
  O=$T/runs/H12/s10l2m$M B=H7S10 BASE_E="RELION_H7_S10=0" CAND_E="RELION_H7_S10=$M" bash $T/runs/H7/s8/l2.sh > s10l2m$M.out 2>&1
  cut -c1-400 s10l2m$M.out
  for R in L5 G3 RE2; do
    echo "-- $R: $(grep -a -c 'H7_S10_CHECK ok' s10l2m$M/$R/cand/regime.log) check lines, last: $(grep -a 'H7_S10_CHECK' s10l2m$M/$R/cand/regime.log | tail -1)"
  done
  if grep -a -q "MISMATCH" s10l2m$M/*/cand/regime.log; then grep -a -m3 MISMATCH s10l2m$M/*/cand/regime.log; echo CHECK_MISMATCH; exit 1; fi
  grep -q "S8_L2_DONE" s10l2m$M.out || { echo L2_INCOMPLETE; exit 1; }
  grep -a -q "EXIT_CODE [1-9]" s10l2m$M.out && { echo L2_RUN_FAILED; exit 1; }
done
echo "== A/B $(date +%T)"
OFF="RELION_H7_S10=0"
B=H7S10 O=$T/runs/H12/s10ab ARMS="base8:NTHREADS=8,$OFF cand8:NTHREADS=8 cand12:NTHREADS=12 cand16:NTHREADS=16 cand8-2:NTHREADS=8 base8-2:NTHREADS=8,$OFF" bash $T/runs/H10/ab.sh > s10ab.out 2>&1
sed -n '/^arm /,$p' s10ab.out | grep -v "^run " | head -30
echo "CHAIN10_DONE $(date +%T)"
