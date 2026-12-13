#!/usr/bin/env bash
# opt/int18 joined-pass kernel profile on FIX-RIB-MB6K v3 (point J12) (I86 follow-up: re-rank the joined-pass kernels after slices 2-4): ncu on follower 1 of
# builds/INT18, same window as runs/I86/queue-s2n.sh (launch-skip 3000, 80 launches of the matched kernels); summary
# + SASS of BP8, grouped wavg and fine diff2; the ncu report is deleted after recording. Launch from the testbed root.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
D=runs/INT18/ncu-r1
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
hdr "ncu J12 (FIX-RIB-MB6K v3) N18N"
NCU_K='wavg_tiled|backproject3D_bp8|diff2_fine|i86_shift_table' NCU_SKIP=3000 NCU_N=80 \
  flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J12 --arms N18N.1
echo rc_ncu=$?
R=$D/J12-N18N.1/ncu
python3 runs/I86/ncu_summary.py $R/details.csv > $D/summary.md; echo rc_sum=$?
tail -8 $D/summary.md
for k in backproject3D_bp8 wavg_tiled_grp diff2_fine_pre_g; do
  # the kernel's longest launch (ordinal among its own launches), not its first: first launches can be tiny calls
  n=$(python3 -c "import sys;r=[l.split('|') for l in open('$D/summary.md') if l.startswith('| ') and '$k' in l.split('|')[2]];print(max(range(len(r)),key=lambda i:float(r[i][5])) if r else 0)")
  python3 runs/I86/ncu_sass.py $R/rep.ncu-rep $k $n > $D/sass_$k.txt 2>&1; echo "== $k (launch $n of its kind)"; head -30 $D/sass_$k.txt
done
rm -f $R/rep.ncu-rep
python3 tools/clean_runs.py --apply $D
du -sh $D
hdr "INT18_NCU_DONE"
