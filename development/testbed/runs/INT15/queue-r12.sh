#!/bin/bash
# Queue r12 (after queue-r11): second L3-MBRIB candidate run of INT15 (POL-GATES run budget: two candidate runs
# against the existing base receipts).
#   Q11_PID=<queue-r11 bash pid> bash runs/INT15/queue-r12.sh > runs/INT15/queue-r12.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
Q11=${Q11_PID:-}
if [ -n "$Q11" ]; then while kill -0 "$Q11" 2>/dev/null; do sleep 20; done; fi
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9
echo "== L3-MBRIB candidate INT15 run 2 -> runs/INT15/l3-r2 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"
python3 -u runs/I66/l3.py runs/INT15/l3-r2 --build INT15; echo "rc_l3=$?"
echo "== QUEUE_R12_DONE $(date +%H:%M:%S)"
