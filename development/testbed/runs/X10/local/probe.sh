#!/bin/bash
# Local-search probe (diagnostic only, 2026-12-05) on the opt/int6 head build (builds/I59 @ 342ae688), FIX-BG-L3:
#  1. nsys -t cuda on both followers: per-iteration two-follower GPU busy, kernel classes per particle, fine-pass
#     job counts, local iterations vs global (local_kern.py).
#  2. MPS ABBA (off, mps, mps, off): shared-context upper bound for removing two-context switching per iteration
#     phase (setup change, NOT a candidate).
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/X10/local; B=${B:-I59}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha)"
run_arm() { # name env...
  local name=$1; shift; local D=$O/$name
  rm -rf $D; mkdir -p $D; echo "$B $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star')"
}
echo "== 1. nsys, both followers"
P=$O/prof; rm -rf $P $O/tmp; mkdir -p $P $O/tmp
run_arm nsys TMPDIR=$O/tmp "RANK_WRAPPER=/opt/cuda/current/bin/nsys profile -t cuda -s none --cpuctxsw=none -o $P/prof_%q{OMPI_COMM_WORLD_RANK} -f true"
for r in 1 2; do
  /opt/cuda/current/bin/nsys export -t sqlite -o $P/prof_$r.sqlite -f true $P/prof_$r.nsys-rep > $P/export_$r.log 2>&1; echo "export r$r rc=$?"
done
rm -f $P/*.nsys-rep $P/prof_0*; rm -rf $O/tmp
python3 $O/local_kern.py 0.15 $O/nsys/run.log $P/prof_1.sqlite $P/prof_2.sqlite > $O/local_kern.out 2>&1; echo "analysis rc=$?"
echo "== 2. MPS ABBA"
run_arm off-1
export CUDA_MPS_PIPE_DIRECTORY=/tmp/x10-mps/pipe CUDA_MPS_LOG_DIRECTORY=/tmp/x10-mps/log
mkdir -p $CUDA_MPS_PIPE_DIRECTORY $CUDA_MPS_LOG_DIRECTORY
stop_mps() { echo quit | nvidia-cuda-mps-control 2>/dev/null; sleep 2; }
trap stop_mps EXIT
if nvidia-cuda-mps-control -d; then
  sleep 2
  run_arm mps-1
  run_arm mps-2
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
print('arm    wall    E_total  it1   it2   global(it3-10)  local(it11-20)  [final iteration timer not printed]')
for a in ('nsys', 'off-1', 'mps-1', 'mps-2', 'off-2'):
    r = parse_refine_log(f'{O}/{a}/run.log')
    its = r['iterations']
    e = lambda i: its[i]['expectation_seconds'] or 0.0
    g = sum(e(i) for i in range(2, len(its) - 1) if not its[i].get('local_searches'))
    l = sum(e(i) for i in range(2, len(its) - 1) if its[i].get('local_searches'))
    print(f"{a:6s} {r['wall_seconds']:6.1f} {r['expectation_seconds_total']:7.2f} {e(0):5.2f} {e(1):5.2f} {g:8.2f} {l:14.2f}")
EOF
bash $T/tools/clean_run.sh $O/nsys $O/off-1 $O/mps-1 $O/mps-2 $O/off-2 > /dev/null
echo LOCAL_PROBE_DONE
