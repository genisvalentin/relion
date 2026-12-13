#!/bin/bash
# Queue r10 (after queue-r9): INT16 (= opt/int15 + I78-S2) build, same-call I78 check (curves + translation), timed
# all-on vs slice 1 only at U1/U7 (j2) and U1 (j6), then timer diagnostics. Requires a passed INT15 I72 check.
#   Q9_PID=<queue-r9 bash pid> bash runs/INT16/queue-r10.sh > runs/INT16/queue-r10.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
Q9=${Q9_PID:-}
if [ -n "$Q9" ]; then while kill -0 "$Q9" 2>/dev/null; do sleep 20; done; fi
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
stamp() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
if ! grep -q '^rc_check=0' runs/INT15/queue-r5.out || grep -q '^INVALID' runs/INT15/queue-r5.out; then
  echo "INT15 I72 check did not pass: INT16 not built"; exit 1
fi
SHA=$(git -C src/wt/INT16 rev-parse HEAD)
stamp "INT16 build $SHA"
bash runs/INT16/build.sh "$SHA" > runs/INT16/build.out 2>&1; rc=$?; tail -2 runs/INT16/build.out; echo "rc_build=$rc"
[ $rc -eq 0 ] || { grep -E 'error|Error' builds/INT16/build.log | head -20; exit 1; }

exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9

stamp "INT16 I78 check U1, U7, J14"
python3 -u runs/I63/census.py runs/INT16/check-r1 --points U1,U7,J14 --arms OK; echo "rc_check=$?"
if grep -q '^INVALID' runs/INT16/queue-r10.out; then echo "check arm invalid: stop before timing"; exit 1; fi

stamp "INT16 timed U1, U7 (j2): all on / slice 1 only"
python3 -u runs/I63/census.py runs/INT16/ab-r1 --points U1,U7 --arms O.1,O3.1,O3.2,O.2; echo "rc_ab=$?"
stamp "INT16 timed U1 (j6): all on / slice 1 only"
python3 -u runs/I63/census.py runs/INT16/ab-r1 --points U1 --arms Oj6.1,O3j6.1,O3j6.2,Oj6.2; echo "rc_ab_j6=$?"
stamp "INT16 diagnostics U1, U7"
python3 -u runs/I63/census.py runs/INT16/diag-r1 --points U1,U7 --arms OD; echo "rc_diag=$?"
stamp "QUEUE_R10_DONE"
