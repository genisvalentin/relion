#!/bin/bash
# Queue r13 (after queue-r12): I64 back-projection dispatch screen on INT16 (timing only; atomic order differs, so not
# bitwise): default BP8 (O), BB7 tiled (OB7), BP8 unsplit (OS1), BP8 with the pre-H13 split policy (OSP).
# U1 interleaved n = 2, J14 n = 1 per arm.
#   Q12_PID=<queue-r12 bash pid> bash runs/I64/queue-r13.sh > runs/I64/queue-r13.out 2>&1
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
Q12=${Q12_PID:-}
if [ -n "$Q12" ]; then while kill -0 "$Q12" 2>/dev/null; do sleep 20; done; fi
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
[ -x builds/INT16/bin/relion_refine_mpi ] || { echo "no INT16 build"; exit 1; }
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9
stamp() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
stamp "I64 BP screen U1"
python3 -u runs/I63/census.py runs/I64/bpscreen-r1 --points U1 --arms O.1,OB7.1,OS1.1,OSP.1,OSP.2,OS1.2,OB7.2,O.2; echo "rc_u1=$?"
stamp "I64 BP screen J14"
python3 -u runs/I63/census.py runs/I64/bpscreen-r1 --points J14 --arms O.1,OB7.1,OS1.1,OSP.1; echo "rc_j14=$?"
stamp "QUEUE_R13_DONE"
