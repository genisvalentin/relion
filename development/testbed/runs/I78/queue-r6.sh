#!/bin/bash
# Queue r6 (after queue-r5): I78 single-body coverage. One regular TRPV5-50K iteration (FINAL=0, from trunk it015)
# with the opt/int14 build and RELION_I78_FSC=2: the stock leader FSC (phases recorded) and the concurrent path must
# give bitwise identical curves. replay.sh takes the bench lock and the GPU lock itself.
#   Q5_PID=<queue-r5 bash pid> bash runs/I78/queue-r6.sh > runs/I78/queue-r6.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
Q5=${Q5_PID:-}
if [ -n "$Q5" ]; then while kill -0 "$Q5" 2>/dev/null; do sleep 20; done; fi
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT
echo "== I78 TRPV5 single-body check $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online)"
FINAL=0 CKPT=15 bash runs/TRPV5P/replay.sh runs/I78/trpv5-check-r1 INT14 plain RELION_I78_FSC=2; echo "rc_trpv5=$?"
grep -a -E 'I78_CHECK|Calculating solvent-corrected|EXIT_CODE|WALL_SECONDS|I49 cuFFT|failed to create' runs/I78/trpv5-check-r1/run.log | head -8
echo "== QUEUE_R6_DONE $(date +%H:%M:%S)"
