#!/bin/bash
# chain 13 (builds/H13b = wp/H13 @ f7255719: H13 + FD3 exponentiate fix + H13-S2 host loops): L2 parity with the FD3
# bitwise check (cand = RELION_H13_FD3=2) and FD3 mode 1 vs 0 (POSE_IDENTICAL expected now that exponentiate_weights_fine
# reads per-entry translations), H13-S2 host loops on vs off (RELION_H13_HOSTPAR=0; L2 runs one iteration, so this
# covers the E-step teardown/initZeros paths only), then the BG L3 same-binary A/B with attribution arms.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
grep -q BUILD_OK build_h13b.out || { echo "NO BUILD"; exit 1; }
for M in 2 1; do
  echo "== L2 FD3 mode $M $(date +%T)"
  O=$T/runs/H12/h13bl2m$M B=H13b BASE_E="RELION_H13_FD3=0" CAND_E="RELION_H13_FD3=$M" bash $T/runs/H7/s8/l2.sh > h13bl2m$M.out 2>&1
  cut -c1-400 h13bl2m$M.out | grep -v "differ      0"
  for R in L5 G3 RE2; do
    echo "-- $R: $(grep -a -c 'FD3_CHECK ok' h13bl2m$M/$R/cand/regime.log) check lines, last: $(grep -a -o 'FD3_CHECK ok.*' h13bl2m$M/$R/cand/regime.log | tail -1)"
  done
  if grep -a -q "MISMATCH" h13bl2m$M/*/cand/regime.log; then grep -a -m3 MISMATCH h13bl2m$M/*/cand/regime.log; echo CHECK_MISMATCH; exit 1; fi
  grep -q "S8_L2_DONE" h13bl2m$M.out || { echo L2_INCOMPLETE; exit 1; }
  grep -a -q "EXIT_CODE [1-9]" h13bl2m$M.out && { echo L2_RUN_FAILED; exit 1; }
  grep -q "POSE_IDENTICAL=0" h13bl2m$M.out && { echo POSES_DIFFER; exit 1; }
done
echo "== L2 HOSTPAR $(date +%T)"
O=$T/runs/H12/h13bl2hp B=H13b BASE_E="RELION_H13_HOSTPAR=0" CAND_E="RELION_H13_HOSTPAR=1" bash $T/runs/H7/s8/l2.sh > h13bl2hp.out 2>&1
cut -c1-400 h13bl2hp.out | grep -v "differ      0"
echo "== A/B $(date +%T)"
OFF="RELION_H13_BP8POLICY=0,RELION_H13_KSPLIT_CAP=0,RELION_H13_FD3=0,RELION_H13_HOSTPAR=0"
B=H13b O=$T/runs/H12/h13bab ARMS="base8:NTHREADS=8,$OFF cand8:NTHREADS=8 cand8-nofd3:NTHREADS=8,RELION_H13_FD3=0 cand8-nohost:NTHREADS=8,RELION_H13_HOSTPAR=0 cand8-t2:NTHREADS=8,RELION_H10_TURNS=2 cand12:NTHREADS=12 cand8-2:NTHREADS=8 base8-2:NTHREADS=8,$OFF" bash $T/runs/H10/ab.sh > h13bab.out 2>&1
sed -n '/^arm /,$p' h13bab.out | grep -v "^run \|grid=match" | head -30
echo "CHAIN13_DONE $(date +%T)"
