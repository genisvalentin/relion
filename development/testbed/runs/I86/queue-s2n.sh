#!/usr/bin/env bash
# I86-S2 J14 kernel profile: ncu on follower 1 of builds/I86b (tables on), same window as runs/I86/queue-r2.sh
# (launch-skip 3000) plus the table builder; summary + SASS breakdown of BP8 and wavg; report deleted after recording.
# Launch from the testbed root.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I86/ncu-s2-r1
hdr "ncu J14 S2N"
NCU_K='wavg_tiled|backproject3D_bp8|diff2_fine|i86_shift_table' NCU_SKIP=3000 NCU_N=80 \
  flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J14 --arms S2N.1
echo rc_ncu=$?
R=$D/J14-S2N.1/ncu
python3 runs/I86/ncu_summary.py $R/details.csv > $D/summary.md
tail -6 $D/summary.md
for k in backproject3D_bp8 wavg_tiled i86_shift_table; do
  python3 runs/I86/ncu_sass.py $R/rep.ncu-rep $k 0 > $D/sass_$k.txt 2>&1; echo "== $k"; cat $D/sass_$k.txt
done
rm -f $R/rep.ncu-rep
python3 tools/clean_runs.py --apply $D
hdr "I86_S2N_DONE"
