#!/bin/bash
# chain 15 (builds/H14a = wp/H14 @ 84125f47: H13c + H14-S1 device-resident preread images + S2 per-shell wdiff2s sums).
# 1. L2 with both check modes (cand) vs both off (base): WDIFF=2 compares every particle's device shell sums with the
#    host sums (aborts on a mismatch); L2 runs one E-step, so the image cache only fills there.
# 2. L2 pose parity, defaults vs both off.
# 3. L3 verification run with both check modes (untimed): cache hits from iteration 2 on are compared bitwise.
# 4. L3 same-binary A/B (base = both off), attribution arms, --j 12/16.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
grep -q BUILD_OK build_h14a.out || { echo "NO BUILD"; exit 1; }
OFF="RELION_H14_IMGCACHE=0 RELION_H14_WDIFF=0"
echo "== L2 check modes $(date +%T)"
O=$T/runs/H12/h14l2chk B=H14a BASE_E="$OFF" CAND_E="RELION_H14_IMGCACHE=2 RELION_H14_WDIFF=2" bash $T/runs/H7/s8/l2.sh > h14l2chk.out 2>&1
cut -c1-300 h14l2chk.out | grep -v "differ      0"
for R in L5 G3 RE2; do
  f=h14l2chk/$R/cand/regime.log
  echo "-- $R: $(grep -a -c 'H14_WDIFF_CHECK ok' $f) wdiff ok lines, last: $(grep -a 'H14_WDIFF_CHECK ok' $f | tail -1); mismatches: $(grep -a -c MISMATCH $f); $(grep -a 'H14_IMGCACHE rank' $f | head -2 | tr '\n' ' ')"
done
grep -q "S8_L2_DONE" h14l2chk.out || { echo L2_INCOMPLETE; exit 1; }
grep -a -q "EXIT_CODE [1-9]" h14l2chk.out && { echo L2_RUN_FAILED; exit 1; }
echo "== L2 parity defaults $(date +%T)"
O=$T/runs/H12/h14l2 B=H14a BASE_E="$OFF" CAND_E="RELION_H14_IMGCACHE=1" bash $T/runs/H7/s8/l2.sh > h14l2.out 2>&1
cut -c1-300 h14l2.out | grep -v "differ      0"
grep -q "S8_L2_DONE" h14l2.out || { echo L2_INCOMPLETE; exit 1; }
grep -a -q "EXIT_CODE [1-9]" h14l2.out && { echo L2_RUN_FAILED; exit 1; }
grep -q "POSE_IDENTICAL=0" h14l2.out && { echo POSES_DIFFER; exit 1; }
echo "== L3 check run $(date +%T)"
B=H14a O=$T/runs/H12/h14chk ARMS="chk8:NTHREADS=8,RELION_H14_IMGCACHE=2,RELION_H14_WDIFF=2" bash $T/runs/H10/ab.sh > h14chk.out 2>&1
f=h14chk/chk8/run.log
grep -a "WALL_SECONDS" h14chk.out
echo "imgcache check ok lines: $(grep -a -c 'H14_IMGCACHE_CHECK ok' $f) last: $(grep -a 'H14_IMGCACHE_CHECK ok' $f | tail -1)"
echo "wdiff check ok lines: $(grep -a -c 'H14_WDIFF_CHECK ok' $f) last: $(grep -a 'H14_WDIFF_CHECK ok' $f | tail -1)"
echo "mismatches: $(grep -a -c MISMATCH $f)"
grep -a "H14_IMGCACHE rank" $f | head -3
grep -a "H14_IMGCACHE rank" $f | tail -2
grep -a -q "EXIT_CODE 0" h14chk.out || { echo CHECK_RUN_FAILED; exit 1; }
grep -a -q MISMATCH $f && { echo CHECK_MISMATCH; exit 1; }
echo "== A/B $(date +%T)"
OFFC="RELION_H14_IMGCACHE=0,RELION_H14_WDIFF=0"
B=H14a O=$T/runs/H12/h14ab ARMS="base8:NTHREADS=8,$OFFC cand8:NTHREADS=8 cand8-noimg:NTHREADS=8,RELION_H14_IMGCACHE=0 cand8-nowd:NTHREADS=8,RELION_H14_WDIFF=0 cand12:NTHREADS=12 cand16:NTHREADS=16 cand8-2:NTHREADS=8 base8-2:NTHREADS=8,$OFFC" bash $T/runs/H10/ab.sh > h14ab.out 2>&1
sed -n '/^arm /,/^gate vs session/p' h14ab.out
grep -a "0.10 A=" h14ab.out | sort | uniq -c | awk '{print $1, $NF, $(NF-1)}'
grep -a -c "0.10 A=FAIL" h14ab.out
bash $T/tools/clean_run.sh $T/runs/H12/h14chk/chk8 $(for a in base8 cand8 cand8-noimg cand8-nowd cand12 cand16 cand8-2 base8-2; do echo $T/runs/H12/h14ab/$a; done) > /dev/null
echo "CHAIN15_DONE $(date +%T)"
