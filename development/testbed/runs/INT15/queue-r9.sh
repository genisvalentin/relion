#!/bin/bash
# Queue r9 (after queue-r8): INT15 nsys traces (followers under nsys -t cuda,nvtx; RELION_NVTX_STAGES=1) at U1 and J14
# for the kernel/copy union and per-kernel totals of the remaining multi-body cost. Wall not comparable.
#   Q8_PID=<queue-r8 bash pid> bash runs/INT15/queue-r9.sh > runs/INT15/queue-r9.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
Q8=${Q8_PID:-}
if [ -n "$Q8" ]; then while kill -0 "$Q8" 2>/dev/null; do sleep 20; done; fi
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
[ -x builds/INT15/bin/relion_refine_mpi ] || { echo "no INT15 build"; exit 1; }
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9
echo "== INT15 traces U1, J14 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"
python3 -u runs/I63/census.py runs/INT15/trace-r1 --points U1,J14 --arms NX; echo "rc_trace=$?"
echo "== QUEUE_R9_DONE $(date +%H:%M:%S)"
