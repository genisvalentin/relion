#!/usr/bin/env bash
# INT20 stage timers (I68 ceiling): N20T at U7 (body pass, 2 active) and J12 (joined pass) on the INT20 default.
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=runs/INT20/timers-r1
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U7,J12 --arms N20T; echo rc=$?
for d in $D/U7-N20T $D/J12-N20T; do echo "== $d"; grep -E "^STAGE" $d/run.log | grep -v "calls 0$" | awk '{$1="";print}' | cut -c1-110; done
python3 tools/clean_runs.py --apply $D > /dev/null
du -sh $D
echo "== INT20_TIMERS_DONE $(date +%T)"
