#!/bin/bash
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/X10/prof; B=$T/builds/BP8/bin
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
cd $T
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock -x 8
mkdir -p $O/perf; echo "PERF_OUT=$O/perf RANK_WRAPPER=$O/perfwrap.sh" > $O/perf/arm_env.txt
( env PERF_OUT=$O/perf RANK_WRAPPER=$O/perfwrap.sh RELION_BIN=$B OUTDIR=$O/perf/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $O/perf/run.log 2>&1 ) &
pid=$!; bash $T/tools/runmon.sh $O/perf/runmon.csv $pid > /dev/null 2>&1 & wait $pid
echo "perf: $(grep -a WALL_SECONDS $O/perf/run.log) $(grep -a EXIT_CODE $O/perf/run.log)"
