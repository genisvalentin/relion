#!/bin/bash
# Queue r4 (after queue-r3): INT14 stage/serial-phase timers, then the I71 --j sweep on INT14 (and the v12-equivalent
# all-off arm at j2/j4 to show whether the code changes unlocked thread scaling).
#   bash runs/I71/queue-r4.sh > runs/I71/queue-r4.out 2>&1   (blocks on the bench lock until queue-r3 exits)
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
stamp() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
# wait for queue-r3 (its INT14 build and runs) to finish before competing for the lock
Q3=${Q3_PID:-}
if [ -n "$Q3" ]; then while kill -0 "$Q3" 2>/dev/null; do sleep 20; done; fi
grep -q QUEUE_R3_DONE runs/INT14/queue-r3.out || { echo "queue-r3 did not finish"; exit 1; }
[ -x builds/INT14/bin/relion_refine_mpi ] || { echo "no INT14 build"; exit 1; }
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9
mkdir -p runs/I71

stamp "INT14 diagnostics U1,U7,J14 (stage + serial-phase timers)"
python3 -u runs/I63/census.py runs/INT14/diag-r1 --points U1,U7,J14 --arms MD; echo "rc_diag=$?"

stamp "I71 U1: INT14 j2,j4,j6,j8 interleaved"
python3 -u runs/I63/census.py runs/I71/jsweep-r1 --points U1 --arms M.1,Mj4.1,Mj6.1,Mj8.1,Mj8.2,Mj6.2,Mj4.2,M.2; echo "rc_u1=$?"
stamp "I71 U1: v12-equivalent (all off) j2,j4"
python3 -u runs/I63/census.py runs/I71/jsweep-r1 --points U1 --arms M0.1,M0j4.1,M0j4.2,M0.2; echo "rc_u1_off=$?"
stamp "I71 J14: INT14 j2,j4"
python3 -u runs/I63/census.py runs/I71/jsweep-r1 --points J14 --arms M.1,Mj4.1,Mj4.2,M.2; echo "rc_j14=$?"
stamp "QUEUE_R4_DONE"
