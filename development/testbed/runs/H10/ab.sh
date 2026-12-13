#!/bin/bash
# H10: combined-path A/B with a build per arm ("name:BUILD=<build>,ENV=VAL,..."; default build $B). Otherwise as runs/H7/s7/jscale.sh.
# raising --j is a valid speedup). Arms "name:ENV=VAL,ENV=VAL" (default: j4 j8 j10 j12 j12 j10 j8 j4, ABBA around j4).
# Per arm: wall, E-step blocks, AC, CPU MHz, average CPUs used by the container cgroup, seconds of cgroup CPU
# throttling (the container is capped at 16 CPUs). Gates: every arm vs the first arm; cand* arms vs pinned v1.
set -u
T=/opt/relion-opt-tools/testbed; O=${O:-$T/runs/H7/s7/jscale}; B=${B:-I59}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha); cpu.max $(cat /sys/fs/cgroup/cpu.max)"
run_arm() { # name env...
  local name=$1; shift; local D=$O/$name; local BB=$B; local a; local rest=(); for a in "$@"; do case $a in BUILD=*) BB=${a#BUILD=};; *) rest+=("$a");; esac; done; set -- "${rest[@]}"; (cd $T/builds/$BB && sha256sum -c --quiet executables.sha256) || { echo "bad build $BB"; return; }
  rm -rf $D; mkdir -p $D; echo "$BB $(cat $T/builds/$BB/source.sha) $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$BB/bin OUTDIR=$D/run timeout 1200 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star')"
}
ARMS=${ARMS:-"base-j4-1:NTHREADS=4 cand-j8-1:NTHREADS=8 cand-j10-1:NTHREADS=10 cand-j12-1:NTHREADS=12 cand-j12-2:NTHREADS=12 cand-j10-2:NTHREADS=10 cand-j8-2:NTHREADS=8 base-j4-2:NTHREADS=4"}
names=""
for a in $ARMS; do n=${a%%:*}; e=${a#*:}; run_arm $n ${e//,/ }; names="$names $n"; done
python3 - $O $names <<'EOF'
import sys, csv
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.logs import parse_refine_log
O = sys.argv[1]
print('arm          wall    E_total  it1   it2   global(it3-10)  local(it11-20)  ac  cpu_mhz  cpus_used  throttled_s')
for a in sys.argv[2:]:
    r = parse_refine_log(f'{O}/{a}/run.log')
    its = r['iterations']
    e = lambda i: its[i]['expectation_seconds'] or 0.0
    g = sum(e(i) for i in range(2, len(its) - 1) if not its[i].get('local_searches'))
    l = sum(e(i) for i in range(2, len(its) - 1) if its[i].get('local_searches'))
    rows = list(csv.DictReader(open(f'{O}/{a}/runmon.csv')))
    ac = ''.join(sorted(set(x['ac_online'] for x in rows)))
    mhz = sorted(float(x['cpu_mhz']) for x in rows)[len(rows) // 2] if rows else 0
    f, l_ = rows[0], rows[-1]
    dt = float(l_['epoch']) - float(f['epoch'])
    cpus = (float(l_['cg_usage_s']) - float(f['cg_usage_s'])) / dt if dt > 0 else 0
    thr = (float(l_['cg_throttled_us']) - float(f['cg_throttled_us'])) / 1e6
    print(f"{a:12s} {r['wall_seconds']:6.1f} {r['expectation_seconds_total'] or 0:7.2f} {e(0):5.2f} {e(1):5.2f} {g:8.2f} {l:14.2f}   {ac}  {mhz:6.0f}  {cpus:8.2f}  {thr:10.2f}")
EOF
first=$(echo $names | awk '{print $1}')
if [[ ${GATES:-1} == 1 ]]; then
  for a in $names; do bash $T/tools/postproc.sh $O/$a/run > /dev/null 2>&1; done
  echo "gate vs session $first:"; python3 $T/tools/fsc_metrics.py --gate $O/$first/run $(for a in $names; do [[ $a != $first ]] && echo $O/$a/run; done)
  echo "gate vs pinned v1 baseline:"; python3 $T/tools/fsc_metrics.py --gate $T/runs/L3/baseline_pad1 $(for a in $names; do [[ $a == cand* ]] && echo $O/$a/run; done)
fi
bash $T/tools/clean_run.sh $(for a in $names; do echo $O/$a; done) > /dev/null
echo JSCALE_DONE
