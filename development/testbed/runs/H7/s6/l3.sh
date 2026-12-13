#!/bin/bash
# H7-S6 FIX-BG-L3 timing (builds/H7F, same binary): base = RELION_H7_FIBERS=0, cand = RELION_H7_FIBERS=$H7B.
# ABBA (base, cand, cand, base) unless ARMS is given as "name:env name:env ..."; gates vs session base and pinned v1.
set -u
T=/opt/relion-opt-tools/testbed; O=${O:-$T/runs/H7/s6/l3}; B=${B:-H7F}; FB=${H7B:-8}
V=/workspace/projects/RELION-opt/RELION-CUDA-Development
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha)"
run_arm() { # name env...
  local name=$1; shift; local D=$O/$name
  rm -rf $D; mkdir -p $D; echo "$B $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run timeout 1200 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star') $(grep -a -m1 H7_STATS $D/run.log | cut -c1-160)"
}
ARMS=${ARMS:-"base-1:RELION_H7_FIBERS=0 cand-1:RELION_H7_FIBERS=$FB cand-2:RELION_H7_FIBERS=$FB base-2:RELION_H7_FIBERS=0"}
names=""
for a in $ARMS; do n=${a%%:*}; e=${a#*:}; run_arm $n ${e//,/ }; names="$names $n"; done
python3 - $O $names <<'EOF'
import sys, csv
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.logs import parse_refine_log
O = sys.argv[1]
print('arm      wall    E_total  it1   it2   global(it3-10)  local(it11-20)  ac  cpu_mhz')
for a in sys.argv[2:]:
    r = parse_refine_log(f'{O}/{a}/run.log')
    its = r['iterations']
    e = lambda i: its[i]['expectation_seconds'] or 0.0
    g = sum(e(i) for i in range(2, len(its) - 1) if not its[i].get('local_searches'))
    l = sum(e(i) for i in range(2, len(its) - 1) if its[i].get('local_searches'))
    rows = list(csv.DictReader(open(f'{O}/{a}/runmon.csv')))
    ac = set(x['ac_online'] for x in rows)
    mhz = sorted(float(x['cpu_mhz']) for x in rows)[len(rows) // 2] if rows else 0
    print(f"{a:8s} {r['wall_seconds']:6.1f} {r['expectation_seconds_total'] or 0:7.2f} {e(0):5.2f} {e(1):5.2f} {g:8.2f} {l:14.2f}   {''.join(sorted(ac))}  {mhz:.0f}")
EOF
first=$(echo $names | awk '{print $1}')
if [[ ${GATES:-1} == 1 ]]; then
  for a in $names; do bash $T/tools/postproc.sh $O/$a/run > /dev/null 2>&1; done
  echo "gate vs session $first:"; python3 $T/tools/fsc_metrics.py --gate $O/$first/run $(for a in $names; do [[ $a != $first ]] && echo $O/$a/run; done)
  echo "gate vs pinned v1 baseline:"; python3 $T/tools/fsc_metrics.py --gate $T/runs/L3/baseline_pad1 $(for a in $names; do [[ $a == cand* ]] && echo $O/$a/run; done)
fi
bash $T/tools/clean_run.sh $(for a in $names; do echo $O/$a; done) > /dev/null
echo S6_L3_DONE
