#!/usr/bin/env bash
# I70: build v11 + I60 (wp/I60-fourier-window-log @ 7f8f873a) and replay U1, U10, J12 on the v3 multi-body fixture;
# U1 also with the v11 control (poses must not move; logging only). Records checked by runs/I70/check.py.
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I70/mb-r1
[[ ! -e $D ]] || { echo "exists: $D (campaign done; use a new directory)"; exit 2; }
[[ -x builds/I60MB/bin/relion_refine_mpi ]] || { rm -rf builds/I60MB; bash runs/I70/build.sh $(git -C src/wt/I60 rev-parse HEAD) || { echo I60MB_BUILD_FAIL; exit 1; }; }
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms W70R.1,W70.1; echo rc_u1=$?
python3 runs/I64/posecmp.py $D/U1-W70R.1 $D/U1-W70.1 > $D/posecmp_U1.txt 2>&1; echo rc_p=$?; tail -4 $D/posecmp_U1.txt
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U10,J12 --arms W70.1; echo rc_u10j12=$?
python3 runs/I70/check.py $D; echo rc_check=$?
python3 tools/clean_runs.py --apply $D > /dev/null
du -sh $D
echo "== I70_DONE $(date +%T)"
