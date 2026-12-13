#!/usr/bin/env bash
# I65 qualification (opt/int19, v3 fixture): FD3 same-call check at U1/U7/J12, and U1 poses with each inherited policy
# switched off on its own (FD3 grouping, H13 shift list, H7 fine-barrier elision) against the default.
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I65/q1
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms F65.1,F65C.1,F65G0.1,F65S0.1,F65E0.1; echo rc_u1=$?
for X in F65C.1 F65G0.1 F65S0.1 F65E0.1; do
  python3 runs/I64/posecmp.py $D/U1-F65.1 $D/U1-$X > $D/posecmp_U1_$X.txt 2>&1; echo rc_p_$X=$?; tail -4 $D/posecmp_U1_$X.txt
done
python3 tools/clean_runs.py --apply $D > /dev/null
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U7,J12 --arms F65C.1; echo rc_u7j12=$?
for d in $D/*/; do printf '%s %s\n' "$d" "$(python3 -c "import json,sys;x=json.load(open(sys.argv[1]));print(round(x['wall_s'],1),x['valid'],(x.get('fd3_check') or [''])[-1],x['problems'])" $d/exit.json 2>/dev/null)"; done
du -sh $D
echo "== I65_Q1_DONE $(date +%T)"
