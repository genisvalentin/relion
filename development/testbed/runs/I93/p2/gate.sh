#!/usr/bin/env bash
# I93-P2 offline gate (Issues/I93.md Phase 5): BP8 hybrid column (TAB = 4, K = 40/32/24/16) vs the production table path
# (TAB = 1) on the T = 84 FIX-BG-L3 captures (runs/I93/q5/bp8dump, 240 calls, both followers); median of 3 per call;
# column check bitwise against the table; memcheck on five of the largest calls.
# Pre-registered: a variant goes to host integration only at <= 0.95 of tab with COLUMN_CHECK ok and 0 memcheck errors.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
sha=${1:?pinned sha of the I93 worktree with the TAB = 4 kernel}
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I93/p2/r1
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
[[ -e runs/I93/q5/bp8dump/KEEP ]] || { echo "no kept capture"; exit 2; }
mkdir -p $D/src
git -C src/wt/I93 archive "$sha" src | tar -x -C $D/src
hdr "harness build"
flock $L /opt/cuda/current/bin/nvcc -O3 -lineinfo --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp -I $D/src \
  runs/I93/p2/bp8_time_p2.cu -o $D/bp8_time_p2 > $D/build.log 2>&1; echo rc_harness=$?
[[ -x $D/bp8_time_p2 ]] || { tail -20 $D/build.log; hdr "HARNESS BUILD FAILED"; exit 1; }
ls runs/I93/q5/bp8dump/r*.dump.* | sort -V > $D/calls.txt
hdr "isolated kernel times ($(wc -l < $D/calls.txt) calls, 3 repetitions, median)"
LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh $D/bp8_time_p2 3 $(cat $D/calls.txt) > $D/times.tsv 2>&1; echo rc_time=$?
grep -E "^variant|^sync|^COLUMN_CHECK|^TOTAL_MS" $D/times.tsv
hdr "memcheck: five of the largest calls"
H=$(for f in $(cat $D/calls.txt); do echo "$(stat -c %s $f) $f"; done | sort -nr | head -5 | cut -d' ' -f2 | tr '\n' ' ')
LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh /opt/cuda/current/bin/compute-sanitizer --tool memcheck --print-limit 4 \
  $D/bp8_time_p2 1 $H 2>&1 | grep -E "ERROR SUMMARY|Invalid|sync:|COLUMN_CHECK" | head -6
rm -rf $D/src $D/bp8_time_p2
hdr "I93_P2_GATE_DONE"
