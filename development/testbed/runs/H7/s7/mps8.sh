#!/bin/bash
# H7-S7 diagnostic (setup change, NOT a candidate): MPS bound at the --j 8 operating point. Same binary builds/H7S7,
# slice a on, slice b off. ABBA: off, mps, mps, off. Shows how much of the j8 wall is two-context time slicing.
set -u
T=/opt/relion-opt-tools/testbed; S=$T/runs/H7/s7; O=$S/mps8; B=H7S7
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha)"
ENV="NTHREADS=8 RELION_H7_S7_D2H=0 RELION_H7_S7_EVPTSZ=0"
run_arm() { # name
  local name=$1; local D=$O/$name
  rm -rf $D; mkdir -p $D
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env $ENV RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run timeout 1200 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log)"
}
run_arm off-1
export CUDA_MPS_PIPE_DIRECTORY=/tmp/s7-mps/pipe CUDA_MPS_LOG_DIRECTORY=/tmp/s7-mps/log
mkdir -p $CUDA_MPS_PIPE_DIRECTORY $CUDA_MPS_LOG_DIRECTORY
stop_mps() { echo quit | nvidia-cuda-mps-control 2>/dev/null; sleep 2; }
trap stop_mps EXIT
if nvidia-cuda-mps-control -d; then
  sleep 2; run_arm mps-1; run_arm mps-2
  echo "mps server lines: $(grep -a -c -i 'server' $CUDA_MPS_LOG_DIRECTORY/control.log 2>/dev/null)"
  stop_mps; trap - EXIT
else echo "MPS daemon failed to start"; fi
unset CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
run_arm off-2
python3 - $O <<'EOF'
import sys
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.logs import parse_refine_log
O = sys.argv[1]
print('arm    wall    E_total  it1   it2   global(it3-10)  local(it11-20)')
for a in ('off-1', 'mps-1', 'mps-2', 'off-2'):
    r = parse_refine_log(f'{O}/{a}/run.log')
    its = r['iterations']
    e = lambda i: its[i]['expectation_seconds'] or 0.0
    g = sum(e(i) for i in range(2, len(its) - 1) if not its[i].get('local_searches'))
    l = sum(e(i) for i in range(2, len(its) - 1) if its[i].get('local_searches'))
    print(f"{a:6s} {r['wall_seconds']:6.1f} {r['expectation_seconds_total'] or 0:7.2f} {e(0):5.2f} {e(1):5.2f} {g:8.2f} {l:14.2f}")
EOF
bash $T/tools/clean_run.sh $O/off-1 $O/mps-1 $O/mps-2 $O/off-2 > /dev/null
echo MPS8_DONE
