#!/bin/bash
# chain 19 (builds/H14d = wp/H14 @ 7cdc9db8: H14c + H14-S3 FD3 only in global searches + H15-S2a packed-only 3D
# projector textures): L2 parity (both new switches off vs on), then the BG L3 same-binary A/B with attribution arms.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
grep -q BUILD_OK build_h14d.out || { echo "NO BUILD"; exit 1; }
OFF="RELION_H13_FD3=3 RELION_H15_PACKEDONLY=0"
echo "== L2 parity $(date +%T)"
O=$T/runs/H12/h14dl2 B=H14d BASE_E="$OFF" CAND_E="RELION_H15_PACKEDONLY=1" bash $T/runs/H7/s8/l2.sh > h14dl2.out 2>&1
cut -c1-300 h14dl2.out | grep -v "differ      0"
grep -q "S8_L2_DONE" h14dl2.out || { echo L2_INCOMPLETE; exit 1; }
grep -a -q "EXIT_CODE [1-9]" h14dl2.out && { echo L2_RUN_FAILED; exit 1; }
grep -q "POSE_IDENTICAL=0" h14dl2.out && { echo POSES_DIFFER; exit 1; }
echo "== A/B $(date +%T)"
OFFC="RELION_H13_FD3=3,RELION_H15_PACKEDONLY=0"
B=H14d O=$T/runs/H12/h14dab ARMS="base8:NTHREADS=8,$OFFC cand8:NTHREADS=8 cand8-fd3all:NTHREADS=8,RELION_H13_FD3=3 cand8-nopk:NTHREADS=8,RELION_H15_PACKEDONLY=0 cand12:NTHREADS=12 cand8-2:NTHREADS=8 base8-2:NTHREADS=8,$OFFC" bash $T/runs/H10/ab.sh > h14dab.out 2>&1
sed -n '/^arm /,/^gate vs session/p' h14dab.out
grep -a "0.10 A=" h14dab.out | awk '{print $(NF-1), $NF}' | sort | uniq -c
echo "CHAIN19_DONE $(date +%T)"
