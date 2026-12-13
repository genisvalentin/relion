#!/bin/bash
# Queue r2 (after the I77 U1/U12 screen): I66 build + unit test, I79 proof arms, I66 per-call check runs, I66 timed A/B.
#   bash runs/I66/queue-r2.sh > runs/I66/queue-r2.out 2>&1
# build.sh takes and releases the bench lock itself; the queue then holds the bench and GPU locks for the GPU work.
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
stamp() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
SHA=f4901c3dfcee8713fe984b6416e88892cfd15d7e

stamp "I66 build"
bash runs/I66/build.sh $SHA > runs/I66/build.out 2>&1; rc=$?; tail -3 runs/I66/build.out; echo "rc_build=$rc"
[ $rc -eq 0 ] || { grep -E 'error|Error' builds/I66/build.log | head -20; exit 1; }

exec 8<>/tmp/relion-opt-build-or-bench.lock; flock 8
exec 9>"$T/gpu.lock"; flock 9

stamp "I66 unit test"
/usr/bin/time -f 'unit_wall_s %e' builds/I66/bin/i66_body_prior 400 > runs/I66/unit-r1.log 2>&1; echo "rc_unit=$?"
grep -E 'I66_UNIT_PASS|I66_CHECK ok [0-9]+ |mismatch|ERROR|unit_wall' runs/I66/unit-r1.log | tail -4

J=runs/I79/jit-r1
mkdir -p "$J/cudacache"
if [ -z "$(ls -A "$J/cudacache")" ]; then
  stamp "I79 A flag+empty cache"
  CUDA_CACHE_PATH=$T/$J/cudacache python3 -u runs/I62/replay288.py $J/A-flag-cold --updates 1 --disable-ptx-jit; echo "rc_A=$?"
  du -sk "$J/cudacache" | sed 's/^/cache_after_A_kB /'
  stamp "I79 C no flag (same cache)"
  CUDA_CACHE_PATH=$T/$J/cudacache python3 -u runs/I62/replay288.py $J/C-jit --updates 1; echo "rc_C=$?"
  du -sk "$J/cudacache" | sed 's/^/cache_after_C_kB /'
  stamp "I79 B flag+warm cache"
  CUDA_CACHE_PATH=$T/$J/cudacache python3 -u runs/I62/replay288.py $J/B-flag-warm --updates 1 --disable-ptx-jit; echo "rc_B=$?"
else
  echo "I79 proof skipped: $J/cudacache not empty"
fi

mkdir -p runs/I66
stamp "I66 per-call check U1,U7,U12,J14"
python3 -u runs/I63/census.py runs/I66/check-r1 --points U1,U7,U12,J14 --arms K; echo "rc_check=$?"
if grep -q 'INVALID' runs/I66/queue-r2.out; then echo "check arm invalid: stop before timing"; exit 1; fi

stamp "I66 timed A/B U12,J14 S,F,F,S"
python3 -u runs/I63/census.py runs/I66/ab-r1 --points U12,J14 --arms S.1,F.1,F.2,S.2; echo "rc_ab=$?"
stamp "QUEUE_R2_DONE"
