#!/bin/bash
# I49-S4 diagnostic: E-step set-up/teardown split (builds/I49c @ wp/I49-s4, timers only) on FIX-BG-L3.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/I49/s4diag; B=I49c
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
bash $T/runs/X10/wp/build_wp.sh $B > $O/build.out 2>&1; tail -1 $O/build.out
grep -q BUILD_OK $O/build.out || { echo BUILD_FAILED; grep -m5 -i " error" $T/builds/$B/build.log; exit 2; }
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
D=$O/tim; rm -rf $D; mkdir -p $D
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env RELION_MSTEP_TIMERS=1 RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 )
echo "tim $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star')"
for r in 0 1 2; do echo "== rank $r"; grep -a "^MSTEP rank=$r " $D/run.log | sed "s/^MSTEP rank=$r //" | grep -v "^P:  TIMING_\|^i49: \|^W: \|^BP: " ; done
grep -a "^MSTEP rank=1 " $D/run.log > $D/mstep_r1.txt
bash $T/tools/clean_run.sh $D > /dev/null
echo S4DIAG_DONE
