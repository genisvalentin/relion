#!/usr/bin/env bash
# I65 q2: is the single head-pose change under FD3 check / barrier elision off a race in the default (elided) path?
# U1 default x2 and elision-off x2, interleaved; list the changed particles against default .1
# (q2 lost its outputs: posediff failed and the sweep ran anyway; q3 sweeps only after posediff succeeds)
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I65/q3
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms F65.1,F65E0.1,F65.2,F65E0.2,F65C.1; echo rc=$?
{ for X in F65E0.1 F65.2 F65E0.2 F65C.1; do echo "== F65.1 vs $X"; python3 runs/I65/posediff.py $D/U1-F65.1 $D/U1-$X; done
echo "== F65E0.1 vs F65E0.2"; python3 runs/I65/posediff.py $D/U1-F65E0.1 $D/U1-F65E0.2; } 2>&1 | tee $D/posediff.log
[ "$(grep -c '^changed' $D/posediff.log)" -eq 5 ] && python3 tools/clean_runs.py --apply $D > /dev/null
du -sh $D
echo "== I65_Q3_DONE $(date +%T)"
