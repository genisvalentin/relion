#!/bin/bash
# X10 session 4: H8 design 3 / I49 fixed-cost falsifier (env only, base binary builds/BP8): glibc keeps freed memory
# (no arena trim) and never mmaps (large 256^3 volumes reuse heap pages instead of fresh mmap + page faults).
# A pass would be shipped as mallopt() at program start (code change); the env arm itself is diagnostic only.
set -u
T=/opt/relion-opt-tools/testbed; W=$T/runs/X10/wp
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/BP8 && sha256sum -c --quiet executables.sha256) || exit 4
B=$T/builds/BP8/bin
TUN="GLIBC_TUNABLES=glibc.malloc.mmap_max=0:glibc.malloc.trim_threshold=4294967296:glibc.malloc.top_pad=268435456"
run_arm() { # name, env...
  local name=$1; shift; local O=$W/mal/$name
  mkdir -p $O; echo "$*" > $O/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$B OUTDIR=$O/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $O/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $O/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name: $(grep -a WALL_SECONDS $O/run.log) $(grep -a EXIT_CODE $O/run.log) $(grep -a 'Final resolution' $O/run.log | sed 's/.*is: //') iters=$(ls $O/run | grep -c '_half1_model.star')"
  bash $T/tools/clean_run.sh $O > /dev/null
}
run_arm warm
run_arm ctl-1
run_arm mmap0-1 $TUN
run_arm mmap0-2 $TUN
run_arm ctl-2
echo SEQ4_DONE
