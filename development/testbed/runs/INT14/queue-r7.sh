#!/bin/bash
# Queue r7 (after queue-r6): L3-MBRIB qualification of the multi-body head with every change on. INT15 (= opt/int14 +
# I72-H1) when its same-call check passed in queue-r5, otherwise INT14.
#   Q6_PID=<queue-r6 bash pid> bash runs/INT14/queue-r7.sh > runs/INT14/queue-r7.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
Q6=${Q6_PID:-}
if [ -n "$Q6" ]; then while kill -0 "$Q6" 2>/dev/null; do sleep 20; done; fi
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9
BUILD=INT14; OUT=runs/INT14/l3-r1
if grep -q '^rc_check=0' runs/INT15/queue-r5.out 2>/dev/null && ! grep -q '^INVALID' runs/INT15/queue-r5.out && [ -x builds/INT15/bin/relion_refine_mpi ]; then
  BUILD=INT15; OUT=runs/INT15/l3-r1
fi
echo "== L3-MBRIB candidate $BUILD -> $OUT $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"
python3 -u runs/I66/l3.py "$OUT" --build "$BUILD"; echo "rc_l3=$?"
echo "== QUEUE_R7_DONE $(date +%H:%M:%S)"
