#!/bin/bash
# Queue r5 (after queue-r4): INT15 (= opt/int14 + I72-H1 host masked subtraction) build, same-call check, timed A/B.
#   Q4_PID=<queue-r4 bash pid> bash runs/INT15/queue-r5.sh > runs/INT15/queue-r5.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
stamp() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
Q4=${Q4_PID:-}
if [ -n "$Q4" ]; then while kill -0 "$Q4" 2>/dev/null; do sleep 20; done; fi
grep -q QUEUE_R4_DONE runs/I71/queue-r4.out || echo "WARNING: queue-r4 did not report QUEUE_R4_DONE"
SHA=$(git -C src/wt/INT15 rev-parse HEAD)

stamp "INT15 build $SHA"
bash runs/INT15/build.sh "$SHA" > runs/INT15/build.out 2>&1; rc=$?; tail -2 runs/INT15/build.out; echo "rc_build=$rc"
[ $rc -eq 0 ] || { grep -E 'error|Error' builds/INT15/build.log | head -20; exit 1; }

exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9

stamp "INT15 I72-H1 check U1, J14"
python3 -u runs/I63/census.py runs/INT15/check-r1 --points U1,J14 --arms NK; echo "rc_check=$?"
if grep -q '^INVALID' runs/INT15/queue-r5.out; then echo "check arm invalid: stop before timing"; exit 1; fi

stamp "INT15 timed U1, U7: I72-H1 on / off"
python3 -u runs/I63/census.py runs/INT15/ab-r1 --points U1,U7 --arms N.1,NH.1,NH.2,N.2; echo "rc_ab=$?"
stamp "QUEUE_R5_DONE"
