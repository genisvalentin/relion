#!/bin/bash
# Queue r11 (after queue-r10): INT16 I72-H1 (per-radius soft-mask tables) same-call check at U1/U7, then timed
# I72-H1 on (O) / off (OH) at U1/U7, interleaved n = 2, and timer diagnostics with I72-H1 off (ODH).
#   Q10_PID=<queue-r10 bash pid> bash runs/INT16/queue-r11.sh > runs/INT16/queue-r11.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
Q10=${Q10_PID:-}
if [ -n "$Q10" ]; then while kill -0 "$Q10" 2>/dev/null; do sleep 20; done; fi
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
[ -x builds/INT16/bin/relion_refine_mpi ] || { echo "no INT16 build"; exit 1; }
grep -q 'INT16_BUILD_PASS' runs/INT16/build.out || { echo "INT16 build did not pass"; exit 1; }
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9
stamp() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
stamp "INT16 I72-H1 check U1, U7"
python3 -u runs/I63/census.py runs/INT16/check72-r1 --points U1,U7 --arms OK72; echo "rc_check=$?"
if grep -q '^INVALID' runs/INT16/queue-r11.out; then echo "check arm invalid: stop before timing"; exit 1; fi
stamp "INT16 timed U1, U7: I72-H1 on / off"
python3 -u runs/I63/census.py runs/INT16/ab72-r1 --points U1,U7 --arms O.1,OH.1,OH.2,O.2; echo "rc_ab=$?"
stamp "INT16 diagnostics with I72-H1 off (pair to queue-r10 OD)"
python3 -u runs/I63/census.py runs/INT16/diag-r1 --points U1,U7 --arms ODH; echo "rc_diag=$?"
stamp "QUEUE_R11_DONE"
