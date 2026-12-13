#!/bin/bash
# chain 7: L2 parity of builds/H11 (H8-S3 + H11-S1 defaults) against the same binary with the upstream reservation and
# the blocking leader receive (RELION_GPU_THREAD_OVERHEAD_MB=200 RELION_H11_LEADER_SLEEP=0). Regimes L5, G3, RE2.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H11
B=H11 O=$T/runs/H11/l2 BASE_E="RELION_GPU_THREAD_OVERHEAD_MB=200 RELION_H11_LEADER_SLEEP=0" CAND_E="RELION_NOOP=1" REGIMES="L5 G3 RE2" bash $T/runs/H7/s8/l2.sh > l2.out 2>&1
grep -a "POSE_IDENTICAL\|WALL\|differ  *[1-9]\|Error\|ERROR" l2.out | head -30
echo "CHAIN7_DONE $(date +%T)"
