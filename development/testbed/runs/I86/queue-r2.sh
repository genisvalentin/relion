#!/usr/bin/env bash
# I64 back-projection check repeat (maps, shells, poses) and the I86 J14 kernel profile, v2 replay checkpoints.
# Launch from the testbed root after runs/I86/queue-r1.sh has finished. Never edit while running.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
L=/tmp/relion-opt-build-or-bench.lock
python3 runs/I86/patch_census_ncu.py; python3 -m py_compile runs/I63/census.py || exit 1

hdr "I64 BP check r2 at U1: O, OBO, OBO, O (maps and data STARs kept, then swept)"
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/I64/bpcheck-r2 --points U1 --arms O.1,OBO.1,OBO.2,O.2
echo rc_bpcheck=$?
D=runs/I64/bpcheck-r2
python3 runs/I64/mapcmp.py $D/U1-O.1 $D/U1-O.2 $D/U1-OBO.1 $D/U1-OBO.2 --json $D/mapcmp.json; echo rc_mapcmp=$?
python3 runs/I64/shellcmp.py $D/U1-O.1 $D/U1-O.2 $D/U1-OBO.1 $D/U1-OBO.2 --json $D/shellcmp.json; echo rc_shellcmp=$?
python3 runs/I64/shellcmp.py $D/U1-OBO.1 $D/U1-OBO.2 --json $D/shellcmp_obo.json; echo rc_shellcmp_obo=$?
python3 runs/I64/posecmp.py $D/U1-O.1 $D/U1-O.2 $D/U1-OBO.1 $D/U1-OBO.2 > $D/posecmp.txt; echo rc_posecmp=$?; cat $D/posecmp.txt
python3 tools/clean_runs.py --apply $D

hdr "I86 J14 kernel profile: ncu on follower 1 (wavg_tiled, BP8, fine diff2; 60 launches after 3000)"
NCU_K='wavg_tiled|backproject3D_bp8|diff2_fine' NCU_SKIP=3000 NCU_N=60 \
  flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/I86/ncu-r1 --points J14 --arms QN
echo rc_ncu=$?
python3 tools/clean_runs.py --apply runs/I86/ncu-r1
hdr "QUEUE_I86_R2_DONE"
