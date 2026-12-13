#!/bin/bash
# H9 step 1: build the replay harness, then replay the captured BP8 calls (TRPV5 order 6 single dump; RE2 x8 accumulated)
# at headroom 1 and 3 bits. Every GPU step holds both locks (h9_build.sh takes them for the compile).
set -u
T=/opt/relion-opt-tools/testbed; W=$T/runs/X10/wp; H=$W/h9
bash $W/h9_build.sh > $H/build.out 2>&1 || { cat $H/build.out | grep -E "error" | head -20; exit 1; }
tail -1 $H/build.out
L="flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh"
for hr in 1 3; do
  echo "=== headroom $hr: TRPV5 order-6 capture"
  $L env H9_HEADROOM=$hr $H/h9_replay 20 $T/runs/BP8/bp.dump 2>&1 | grep -v HOST_LOADAVG
  echo "=== headroom $hr: RE2 x8 accumulated"
  $L env H9_HEADROOM=$hr $H/h9_replay 20 $(ls $T/runs/BP8/re2dump/bp.dump.* | sort) 2>&1 | grep -v HOST_LOADAVG
done
echo H9_REPLAY_DONE
