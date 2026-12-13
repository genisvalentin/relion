#!/bin/bash
# chain 9: build builds/H12 (= wp/H11 + copy-pad diagnostic); local-loop cost of extra H2D copy volume and count.
# pad1m = 3 x 340 KB per local particle (~1 MB, like the per-pass re-uploads); pad21 = 21 x 1 KB per local particle.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
echo "== build $(date +%T)"
bash $T/runs/X10/wp/build_wp.sh H12 > build.out 2>&1; tail -1 build.out
grep -q BUILD_OK build.out || { echo BUILD_FAILED; grep -m5 -B2 -A8 " error" $T/builds/H12/build.log | head -60; exit 1; }
echo "== pad $(date +%T)"
GATES=0 B=H12 O=$T/runs/H12/pad ARMS="base-1:NTHREADS=8 pad1m-1:NTHREADS=8,RELION_H12_COPYPAD_KB=340 pad21-1:NTHREADS=8,RELION_H12_COPYPAD_KB=1,RELION_H12_COPYPAD_N=7 base-2:NTHREADS=8 pad21-2:NTHREADS=8,RELION_H12_COPYPAD_KB=1,RELION_H12_COPYPAD_N=7 pad1m-2:NTHREADS=8,RELION_H12_COPYPAD_KB=340" bash $T/runs/H10/ab.sh > pad.out 2>&1
sed -n '/^arm /,$p' pad.out | head -10
echo "CHAIN9_DONE $(date +%T)"
