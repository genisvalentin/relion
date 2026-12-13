#!/usr/bin/env bash
# I86 slice 6 offline gate (wp/I86-bp8-col @ $1, kernel variants only; no RELION build): fresh J12 capture on INT18
# (FIX-RIB-MB6K v3), then runs/I86/s6/bp8_time6.cu times tab (INT18 default), pack, col and colp in isolation on every
# rank-1 call (median of 3) and checks the column variant bitwise against the table; memcheck on five large calls.
# Pre-registered: a variant goes on to host integration and in-run J12 only at <= 0.95 of tab with COLUMN_CHECK ok and
# 0 memcheck errors (vault Issues/I86.md, slice 6). Owner session only; waits for the bench lock.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
sha=${1:?pinned sha of wp/I86-bp8-col}
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I86/s6-r1
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
[[ $(git -C src/wt/I86h rev-parse HEAD) == "$sha" && -z $(git -C src/wt/I86h status --porcelain) ]] || { echo "worktree not at $sha or dirty"; exit 2; }
mkdir -p $D/src
git -C src/wt/I86h archive "$sha" src | tar -x -C $D/src
hdr "harness build"
flock $L /opt/cuda/current/bin/nvcc -O3 -lineinfo --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp -I $D/src \
  runs/I86/s6/bp8_time6.cu -o $D/bp8_time6 > $D/build_time.log 2>&1; echo rc_harness=$?
[[ -x $D/bp8_time6 ]] || { hdr "HARNESS BUILD FAILED"; exit 1; }
hdr "capture at J12 (INT18, v3)"
CAP_AT=400 CAP_N=500 CAP_STEP=9 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J12 --arms N18CAP.1
echo rc_cap=$?
hdr "isolated kernel times (3 repetitions, median) and column check"
ls $D/J12-N18CAP.1/bp8dump/r1.dump.* | sort -V > $D/time_calls.txt
LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh $D/bp8_time6 3 $(cat $D/time_calls.txt) > $D/bp8_time6.tsv 2>&1; echo rc_time=$?
grep -E "^variant|^sync|^COLUMN_CHECK|^TOTAL_MS" $D/bp8_time6.tsv
hdr "memcheck: five of the largest calls"
H=$(for f in $(cat $D/time_calls.txt); do echo "$(stat -c %s $f) $f"; done | sort -nr | head -5 | cut -d' ' -f2 | tr '\n' ' ')
LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh /opt/cuda/current/bin/compute-sanitizer --tool memcheck --print-limit 4 \
  $D/bp8_time6 1 $H 2>&1 | grep -E "ERROR SUMMARY|Invalid|sync:|COLUMN_CHECK" | head -6
rm -rf $D/J12-N18CAP.1/bp8dump $D/src $D/bp8_time6
python3 tools/clean_runs.py --apply $D
du -sh $D
hdr "I86_S6_GATE_DONE"
