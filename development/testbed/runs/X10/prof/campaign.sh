#!/bin/bash
# X10 diagnostic profile of FIX-BG-L3 on the v7 head (builds/BP8 = a2456f26). NOT scored timing.
# Arms: timers (RELION_STAGE_TIMERS=1), nsys (-t cuda per rank), perf (flat host profile per rank).
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/X10/prof; B=$T/builds/BP8/bin
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
cd $T
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/BP8 && sha256sum -c executables.sha256) || exit 4
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock -x 8
run_arm() { # name, env..., uses RANK_WRAPPER if set
  local name=$1; shift
  mkdir -p $O/$name; echo "$*" > $O/$name/arm_env.txt
  ( env "$@" RELION_BIN=$B OUTDIR=$O/$name/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $O/$name/run.log 2>&1 ) &
  local pid=$!
  bash $T/tools/runmon.sh $O/$name/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name: $(grep -a WALL_SECONDS $O/$name/run.log) $(grep -a EXIT_CODE $O/$name/run.log)"
}
run_arm timers RELION_STAGE_TIMERS=1
mkdir -p $O/nsys/tmp
run_arm nsys TMPDIR=$O/nsys/tmp "RANK_WRAPPER=/opt/cuda/current/bin/nsys profile -t cuda -s none --cpuctxsw=none -o $O/nsys/prof_%q{OMPI_COMM_WORLD_RANK} -f true"
mkdir -p $O/perf
run_arm perf PERF_OUT=$O/perf RANK_WRAPPER=$O/perfwrap.sh
for r in $O/nsys/prof_*.nsys-rep; do SQLITE_TMPDIR=$O/nsys/tmp /opt/cuda/current/bin/nsys export -t sqlite -o ${r%.nsys-rep}.sqlite -f true $r > /dev/null 2>&1; done
echo CAMPAIGN_DONE
