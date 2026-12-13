#!/bin/bash
# X10 diagnostic (NOT a code-only claim): FIX-BG-L3 v7 head, --j sweep j4,j8,j2,j6 (n3) to test whether the particle loop
# is limited by per-thread host work/latency (wall falls with j) or by GPU throughput (flat). Post-BB6 affinity.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/X10/jsweep; B=$T/builds/BP8/bin
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
cd $T
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock -x 8
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
for j in 4 8 2 6; do
  mkdir -p $O/j$j; echo "NTHREADS=$j" > $O/j$j/arm_env.txt
  ( NTHREADS=$j RELION_BIN=$B OUTDIR=$O/j$j/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $O/j$j/run.log 2>&1 ) &
  pid=$!; bash $T/tools/runmon.sh $O/j$j/runmon.csv $pid > /dev/null 2>&1 & wait $pid
  echo "j$j: $(grep -a WALL_SECONDS $O/j$j/run.log) $(grep -a EXIT_CODE $O/j$j/run.log)"
done
echo SWEEP_DONE
