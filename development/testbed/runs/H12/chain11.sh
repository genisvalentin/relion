#!/bin/bash
# chain 11 (FD2 split fine diff2 on opt/int10, builds/FD2 from src/wt/FD2 @ wp/FD2): build; L2 parity L5/G3/RE2 with the
# bitwise check mode (cand = RELION_FD2=2: the reference kernel runs too and every fine score is compared, abort on any
# difference; base = RELION_FD2=0) and with mode 1, then BG L3 same-binary A/B: j8 base/cand/cand/base + cand j12 x2.
# ab.sh gates cand* vs the pinned v1 baseline and cleans.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
echo "== build $(date +%T)"
bash $T/runs/X10/wp/build_wp.sh FD2 > build_fd2.out 2>&1; tail -1 build_fd2.out
grep -q BUILD_OK build_fd2.out || { echo BUILD_FAILED; grep -m5 -B2 -A8 " error" $T/builds/FD2/build.log | head -60; exit 1; }
for M in 2 1; do
  echo "== L2 mode $M $(date +%T)"
  O=$T/runs/H12/fd2l2m$M B=FD2 BASE_E="RELION_FD2=0" CAND_E="RELION_FD2=$M" bash $T/runs/H7/s8/l2.sh > fd2l2m$M.out 2>&1
  cut -c1-400 fd2l2m$M.out
  for R in L5 G3 RE2; do
    echo "-- $R: $(grep -a -c 'FD2_CHECK ok' fd2l2m$M/$R/cand/regime.log) check lines, last: $(grep -a 'FD2_CHECK' fd2l2m$M/$R/cand/regime.log | tail -1)"
  done
  if grep -a -q "MISMATCH" fd2l2m$M/*/cand/regime.log; then grep -a -m3 MISMATCH fd2l2m$M/*/cand/regime.log; echo CHECK_MISMATCH; exit 1; fi
  grep -q "S8_L2_DONE" fd2l2m$M.out || { echo L2_INCOMPLETE; exit 1; }
  grep -a -q "EXIT_CODE [1-9]" fd2l2m$M.out && { echo L2_RUN_FAILED; exit 1; }
done
echo "== A/B $(date +%T)"
OFF="RELION_FD2=0"
B=FD2 O=$T/runs/H12/fd2ab ARMS="base8:NTHREADS=8,$OFF cand8:NTHREADS=8 cand12:NTHREADS=12 cand8-2:NTHREADS=8 cand12-2:NTHREADS=12 base8-2:NTHREADS=8,$OFF" bash $T/runs/H10/ab.sh > fd2ab.out 2>&1
sed -n '/^arm /,$p' fd2ab.out | grep -v "^run " | head -30
echo "CHAIN11_DONE $(date +%T)"
