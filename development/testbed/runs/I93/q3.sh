#!/usr/bin/env bash
# I93 Phase 4 slice 1 kernel-level measurement + Phase 0 transfer census (builds/I93b). Owner session only.
#  1. nsys census of follower rank 1 (runs/H12/census.sh): K93 (P1-BP8 list on) and K93X (RELION_I93_ACTPX=0).
#  2. ktime.py: whole-run kernel device time by name for both (BP8 is the targeted bucket).
#  3. memcpy_census.py on K93: large transfers by direction/host kind/size, for the V1/V2 site order.
# The sqlite exports are deleted at the end (disk rule).
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
D=$(realpath -m runs/I93/q3)
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p "$D"
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
(cd builds/I93b && sha256sum -c --quiet executables.sha256) || { hdr "I93b executables changed"; exit 1; }
python3 tools/clean_runs.py --min-free-gb 60 || exit 1
for a in K93 K93X; do
  hdr "census $a"
  while pgrep -x cc1plus > /dev/null || pgrep -x cicc > /dev/null || pgrep -f relion_motion_refine > /dev/null; do sleep 10; done
  if [[ $a == K93X ]]; then O=$D/$a B=I93b bash runs/H12/census.sh RELION_I93_ACTPX=0 > $D/$a.out 2>&1
  else O=$D/$a B=I93b bash runs/H12/census.sh > $D/$a.out 2>&1; fi
  head -2 $D/$a.out
  python3 runs/I93/ktime.py $D/$a/prof_r1.sqlite 12
done
hdr "transfer census (K93)"
python3 runs/I93/memcpy_census.py $D/K93/prof_r1.sqlite 1 | head -40
rm -f $D/K93/prof_r1.sqlite $D/K93X/prof_r1.sqlite
du -sh $D
hdr "QUEUE_I93_Q3_DONE"
