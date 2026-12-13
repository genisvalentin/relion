#!/bin/bash
# Queue r8 (after queue-r7): INT15 diagnostics with stage + serial-phase timers (incl. the I78 FSC-phase sub-timers):
# U1 and U7 at j2, U1 at j6. Untimed for A/B purposes (timers on).
#   Q7_PID=<queue-r7 bash pid> bash runs/INT15/queue-r8.sh > runs/INT15/queue-r8.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
Q7=${Q7_PID:-}
if [ -n "$Q7" ]; then while kill -0 "$Q7" 2>/dev/null; do sleep 20; done; fi
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
[ -x builds/INT15/bin/relion_refine_mpi ] || { echo "no INT15 build"; exit 1; }
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9
echo "== INT15 diagnostics U1,U7 (j2) + U1 (j6) $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"
python3 -u runs/I63/census.py runs/INT15/diag-r1 --points U1,U7 --arms ND; echo "rc_diag=$?"
python3 -u runs/I63/census.py runs/INT15/diag-r1 --points U1 --arms NDj6; echo "rc_diag_j6=$?"
echo "== QUEUE_R8_DONE $(date +%H:%M:%S)"
