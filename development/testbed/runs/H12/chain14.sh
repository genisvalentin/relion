#!/bin/bash
# chain 14 (builds/H13c = wp/H13 @ 70f78322: H13b + S3 turns in every iteration by default + S4 FD1 shifts for candidate
# translations only): L2 parity S4 on vs off (RELION_H13_SHIFTLIST), then the BG L3 same-binary A/B with
# base = every H13 change off (incl. RELION_H10_TURNS=3, the opt/int10 default) and attribution arms.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
grep -q BUILD_OK build_h13c.out || { echo "NO BUILD"; exit 1; }
echo "== L2 S4 $(date +%T)"
O=$T/runs/H12/h13cl2s4 B=H13c BASE_E="RELION_H13_SHIFTLIST=0" CAND_E="RELION_H13_SHIFTLIST=1" bash $T/runs/H7/s8/l2.sh > h13cl2s4.out 2>&1
cut -c1-400 h13cl2s4.out | grep -v "differ      0"
grep -q "S8_L2_DONE" h13cl2s4.out || { echo L2_INCOMPLETE; exit 1; }
grep -a -q "EXIT_CODE [1-9]" h13cl2s4.out && { echo L2_RUN_FAILED; exit 1; }
grep -q "POSE_IDENTICAL=0" h13cl2s4.out && { echo POSES_DIFFER; exit 1; }
echo "== A/B $(date +%T)"
OFF="RELION_H13_BP8POLICY=0,RELION_H13_KSPLIT_CAP=0,RELION_H13_FD3=0,RELION_H13_HOSTPAR=0,RELION_H13_SHIFTLIST=0,RELION_H10_TURNS=3"
B=H13c O=$T/runs/H12/h13cab ARMS="base8:NTHREADS=8,$OFF cand8:NTHREADS=8 cand8-noshl:NTHREADS=8,RELION_H13_SHIFTLIST=0 cand8-t3:NTHREADS=8,RELION_H10_TURNS=3 cand12:NTHREADS=12 cand8-2:NTHREADS=8 base8-2:NTHREADS=8,$OFF" bash $T/runs/H10/ab.sh > h13cab.out 2>&1
sed -n '/^arm /,$p' h13cab.out | grep -v "^run \|grid=match" | head -30
echo "CHAIN14_DONE $(date +%T)"
