#!/bin/bash
# Queue r8b (after queue-r8; competes with r9 for the bench lock): INT15 timer diagnostics with I72-H1 off (NDH) at U1
# and U7, the same-build pair to queue-r8's ND arm (stage-level effect of I72-H1).
#   Q8_PID=<queue-r8 bash pid> bash runs/INT15/queue-r8b.sh > runs/INT15/queue-r8b.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
Q8=${Q8_PID:-}
if [ -n "$Q8" ]; then while kill -0 "$Q8" 2>/dev/null; do sleep 20; done; fi
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9
echo "== INT15 diagnostics, I72-H1 off, U1,U7 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"
python3 -u runs/I63/census.py runs/INT15/diag-r1 --points U1,U7 --arms NDH; echo "rc_diag=$?"
echo "== QUEUE_R8B_DONE $(date +%H:%M:%S)"
