#!/bin/bash
# A9 merge qualification on FIX-BG-L3: warm-up, then v8 base (builds/INT4) / A9 / A9 / base; FSC gates vs session base and pinned v1.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/A9/bg
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
for b in INT4 A9; do (cd $T/builds/$b && sha256sum -c --quiet executables.sha256) || exit 4; done
run_arm() { # name build env...
  local name=$1 build=$2; shift 2; local D=$O/$name
  mkdir -p $D; echo "$build $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$build/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  python3 - $D <<'E'
import os, glob, sys
d = sys.argv[1]
fs = sorted(glob.glob(f'{d}/run/run_it0*_half1_model.star')); t = [os.path.getmtime(f) for f in fs]
print(os.path.basename(d), 'it1 %.1f s' % (t[1] - t[0]), end=' | ')
E
  echo "$(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star') $(grep -a -h '^A9_CC' $D/run.log | head -1)"
  bash $T/tools/clean_run.sh $D > /dev/null
}
run_arm warm   INT4
run_arm base-1 INT4
run_arm a9-1   A9
run_arm a9-2   A9
run_arm base-2 INT4
for a in base-1 a9-1 a9-2 base-2; do bash $T/tools/postproc.sh $O/$a/run; done
echo "gate vs session base-1:"; python3 $T/tools/fsc_metrics.py --gate $O/base-1/run $O/a9-1/run $O/a9-2/run $O/base-2/run
echo "gate vs pinned v1 baseline:"; python3 $T/tools/fsc_metrics.py --gate $T/runs/L3/baseline_pad1 $O/a9-1/run $O/a9-2/run
bash $T/tools/clean_run.sh $O/* > /dev/null
echo SEQ_A9_BG_DONE
