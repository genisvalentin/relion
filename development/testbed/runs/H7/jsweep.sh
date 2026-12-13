#!/bin/bash
# H7 pre-check (diagnostic, 2026-12-05): does more in-flight work per follower help on the opt/int6 head?
# FIX-BG-L3 with --j 4 / 8 / 6 / 4 (container CPU quota 16; 2 followers). Not a candidate (user flag).
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/H7/jsweep; B=${B:-I59}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
run_arm() { # name env...
  local name=$1; shift; local D=$O/$name
  rm -rf $D; mkdir -p $D; echo "$B $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star')"
}
run_arm j4-1 NTHREADS=4
run_arm j8-1 NTHREADS=8
run_arm j6-1 NTHREADS=6
run_arm j4-2 NTHREADS=4
python3 - $O <<'EOF'
import sys
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.logs import parse_refine_log
O = sys.argv[1]
print('arm    wall    E_total  it1   it2   global(it3-10)  local(it11-20)')
for a in ('j4-1', 'j8-1', 'j6-1', 'j4-2'):
    r = parse_refine_log(f'{O}/{a}/run.log')
    its = r['iterations']
    e = lambda i: its[i]['expectation_seconds'] or 0.0
    g = sum(e(i) for i in range(2, len(its) - 1) if not its[i].get('local_searches'))
    l = sum(e(i) for i in range(2, len(its) - 1) if its[i].get('local_searches'))
    print(f"{a:6s} {r['wall_seconds']:6.1f} {r['expectation_seconds_total']:7.2f} {e(0):5.2f} {e(1):5.2f} {g:8.2f} {l:14.2f}")
EOF
for a in j4-1 j8-1 j6-1 j4-2; do python3 - $O/$a/runmon.csv $a <<'EOF'
import csv, sys
rows = list(csv.DictReader(open(sys.argv[1])))
thr = [int(r['cg_throttled_us'] or 0) for r in rows]
print(sys.argv[2], 'ac', set(r['ac_online'] for r in rows), 'cg_throttled_us max', max(thr) if thr else None, 'cpu_mhz med', sorted(float(r['cpu_mhz']) for r in rows)[len(rows)//2])
EOF
done
bash $T/tools/clean_run.sh $O/j4-1 $O/j8-1 $O/j6-1 $O/j4-2 > /dev/null
python3 -c "
import pathlib
for a in ['j4-1','j8-1','j6-1','j4-2']:
    for f in pathlib.Path('$O', a).rglob('*.mrc'): f.unlink()
"
echo JSWEEP_DONE
