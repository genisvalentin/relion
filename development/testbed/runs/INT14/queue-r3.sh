#!/bin/bash
# Queue r3: INT14 (v12 + I66 + I77 + I78 + I67) build, per-call checks, timed attribution, L3-MBRIB control and candidate.
#   bash runs/INT14/queue-r3.sh > runs/INT14/queue-r3.out 2>&1   (waits for the bench lock held by queue-r2)
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
stamp() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
SHA=$(git -C src/wt/INT14 rev-parse HEAD)

stamp "INT14 build $SHA"
bash runs/INT14/build.sh "$SHA" > runs/INT14/build.out 2>&1; rc=$?; tail -2 runs/INT14/build.out; echo "rc_build=$rc"
[ $rc -eq 0 ] || { grep -E 'error|Error' builds/INT14/build.log | head -20; exit 1; }

exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9

stamp "INT14 unit test"
builds/INT14/bin/i66_body_prior 400 > runs/INT14/unit-r1.log 2>&1; echo "rc_unit=$?"
grep -E 'I66_UNIT_PASS|I66_CHECK ok 4096|mismatch|ERROR' runs/INT14/unit-r1.log | tail -3

stamp "INT14 checks: U1 (I66+I78+I67), U12 + J14 (I78+I67)"
python3 -u runs/I63/census.py runs/INT14/check-r1 --points U1 --arms MK; echo "rc_check_u1=$?"
python3 -u runs/I63/census.py runs/INT14/check-r1 --points U12,J14 --arms MC; echo "rc_check_u12_j14=$?"
if grep -q '^INVALID' runs/INT14/queue-r3.out; then echo "check arm invalid: stop before timing"; exit 1; fi

stamp "INT14 timed U1: all on / turns on / stock FSC / stock ref prep / all off"
python3 -u runs/I63/census.py runs/INT14/ab-r1 --points U1 --arms M.1,MT.1,MF.1,MR.1,M0.1,M0.2,MR.2,MF.2,MT.2,M.2; echo "rc_u1=$?"
stamp "INT14 timed U12, J14: all on / turns on"
python3 -u runs/I63/census.py runs/INT14/ab-r1 --points U12,J14 --arms M.1,MT.1,MT.2,M.2; echo "rc_u12_j14=$?"

stamp "I79 L3-MBRIB control (V11-Ada, no PTX-JIT flag)"
python3 -u runs/I62/replay288.py runs/I79/control-r1 --updates 45; echo "rc_control=$?"
stamp "INT14 L3-MBRIB candidate (all on)"
python3 -u runs/I66/l3.py runs/INT14/l3-r1 --build INT14; echo "rc_l3=$?"
stamp "QUEUE_R3_DONE"
