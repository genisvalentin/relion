#!/bin/bash
# X10 work packages, session 2 (2026-12-04): build H7S1; H7-S1 A/B on FIX-BG-L3 (env RELION_H7_BPSTREAM, ABBA);
# stage-timer pair (off/on); MPS diagnostic (NOT a candidate: setup change; upper bound on removing two-context
# switching), two MPS runs of the same binary with H7 off and one with H7 on.
set -u
T=/opt/relion-opt-tools/testbed; W=$T/runs/X10/wp
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
bash $W/build_wp.sh H7S1 > $W/build_H7S1.out 2>&1; tail -1 $W/build_H7S1.out
(cd $T/builds/H7S1 && sha256sum -c --quiet executables.sha256) || exit 4
B=$T/builds/H7S1/bin
run_arm() { # name, env...
  local name=$1; shift; local O=$W/h7/$name
  mkdir -p $O; echo "$*" > $O/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$B OUTDIR=$O/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $O/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $O/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name: $(grep -a WALL_SECONDS $O/run.log) $(grep -a EXIT_CODE $O/run.log) $(grep -a 'Final resolution' $O/run.log | sed 's/.*is: //') iters=$(ls $O/run | grep -c '_half1_model.star') $(grep -a -m1 'H7-S1:' $O/run.log | cut -c1-40)"
  bash $T/tools/clean_run.sh $O > /dev/null
}
run_arm off-1
run_arm on-1  RELION_H7_BPSTREAM=1
run_arm on-2  RELION_H7_BPSTREAM=1
run_arm off-2
# H8 design 3 falsifier (env only; a pass would be shipped as mallopt() in code): no arena trimming / fixed mmap threshold
run_arm tun-1 GLIBC_TUNABLES=glibc.malloc.trim_threshold=4294967296:glibc.malloc.top_pad=268435456:glibc.malloc.mmap_threshold=33554432
run_arm tun-2 GLIBC_TUNABLES=glibc.malloc.trim_threshold=4294967296:glibc.malloc.top_pad=268435456:glibc.malloc.mmap_threshold=33554432
run_arm tim-off RELION_STAGE_TIMERS=1
run_arm tim-on  RELION_STAGE_TIMERS=1 RELION_H7_BPSTREAM=1
# MPS diagnostic
export CUDA_MPS_PIPE_DIRECTORY=/tmp/x10-mps/pipe CUDA_MPS_LOG_DIRECTORY=/tmp/x10-mps/log
mkdir -p $CUDA_MPS_PIPE_DIRECTORY $CUDA_MPS_LOG_DIRECTORY
stop_mps() { echo quit | nvidia-cuda-mps-control 2>/dev/null; sleep 2; }
trap stop_mps EXIT
if nvidia-cuda-mps-control -d; then
  sleep 2
  run_arm mps-off-1
  run_arm mps-on-1 RELION_H7_BPSTREAM=1
  run_arm mps-off-2
  grep -a -c "server" $CUDA_MPS_LOG_DIRECTORY/control.log 2>/dev/null | sed 's/^/mps control.log server lines: /'
  stop_mps; trap - EXIT
else echo "MPS daemon failed to start"; fi
echo SEQ2_DONE
