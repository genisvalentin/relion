#!/bin/bash
# H7 wait-policy screen (builds/H7s3 @ 448fc21f): host wait policy of the follower contexts x FT async readbacks, FIX-BG-L3.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/H7/s3/sched; B=H7s3
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
bash $T/runs/X10/wp/build_wp.sh $B > $O/build.out 2>&1; tail -1 $O/build.out
grep -q BUILD_OK $O/build.out || { echo BUILD_FAILED; grep -m5 -i " error" $T/builds/$B/build.log; exit 2; }
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
run_arm() { # name env...
  local name=$1; shift; local D=$O/bg/$name
  rm -rf $D; mkdir -p $D; echo "$B $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star') $(grep -a '^H7_SCHED' $D/run.log | head -2 | tr '\n' ' ')"
}
run_arm def-1   RELION_H7_FTASYNC=0
run_arm block-1 RELION_H7_FTASYNC=0 RELION_H7_SCHED=block
run_arm blockA  RELION_H7_FTASYNC=1 RELION_H7_SCHED=block
run_arm yield-1 RELION_H7_FTASYNC=0 RELION_H7_SCHED=yield
run_arm block-2 RELION_H7_FTASYNC=0 RELION_H7_SCHED=block
run_arm def-2   RELION_H7_FTASYNC=0 RELION_MSTEP_TIMERS=1
for a in def-1 block-1 blockA yield-1 block-2; do bash $T/tools/postproc.sh $O/bg/$a/run > /dev/null 2>&1; done
echo "gate vs def-1:"; python3 $T/tools/fsc_metrics.py --gate $O/bg/def-1/run $O/bg/block-1/run $O/bg/blockA/run $O/bg/yield-1/run $O/bg/block-2/run
echo "== initialise() split (def-2, rank 1 and rank 2)"
for r in 1 2; do grep -a "^MSTEP rank=$r " $O/bg/def-2/run.log | grep "init:\|run: initialise" | sed "s/^MSTEP //"; done
bash $T/tools/clean_run.sh $O/bg/* > /dev/null
echo SCHED_DONE
