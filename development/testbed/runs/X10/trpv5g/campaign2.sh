#!/bin/bash
# X10 diagnostic 2: FIX-TRPV5-50K host attribution of global iterations 2-3 (perf + stage timers, it1-3) and it1-only timers.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/X10/trpv5g; B=$T/builds/BP8/bin
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
cd $T
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock -x 8
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
cat $T/datasets/EMPIAR-10256/subset50k.mrcs > /dev/null
run_arm() { local name=$1 iters=$2; shift 2
  mkdir -p $O/$name; echo "$* iters=$iters" > $O/$name/arm_env.txt
  ( env "$@" EXTRA_FLAGS="--auto_iter_max $iters" RELION_BIN=$B OUTDIR=$O/$name/run bash $T/gpu_lock.sh bash $T/fixtures/TRPV5-50K.sh > $O/$name/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $O/$name/runmon.csv $pid > /dev/null 2>&1 & wait $pid
  echo "$name: $(grep -a WALL_SECONDS $O/$name/run.log) $(grep -a EXIT_CODE $O/$name/run.log)"; }
mkdir -p $O/perf3
run_arm perf3 3 RELION_STAGE_TIMERS=1 PERF_OUT=$O/perf3 RANK_WRAPPER=$T/runs/X10/prof/perfwrap.sh
run_arm timers1 1 RELION_STAGE_TIMERS=1
echo CAMPAIGN2_DONE
