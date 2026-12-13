#!/bin/bash
# X10 session 6: A9 step 1 (measure first): FIX-TRPV5-50K iterations 1-2 (it1 CC unbatched, it2 global order 2)
# with A2 batching on (default) vs RELION_A2_BATCH=0, base binary builds/BP8; sandwich on / off / on.
set -u
T=/opt/relion-opt-tools/testbed; W=$T/runs/X10/wp; O=$W/a9; B=$T/builds/BP8/bin
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/BP8 && sha256sum -c --quiet executables.sha256) || exit 4
cat $T/datasets/EMPIAR-10256/subset50k.mrcs > /dev/null
run_arm() { # name env...
  local name=$1; shift; local D=$O/$name
  mkdir -p $D; echo "$*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" EXTRA_FLAGS="--auto_iter_max 2" RELION_BIN=$B OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/TRPV5-50K.sh > $D/run.log 2>&1 )
  python3 - $D <<'E'
import os, glob, sys
d = sys.argv[1]
fs = sorted(glob.glob(f'{d}/run/run_it0*_half1_model.star')); t = [os.path.getmtime(f) for f in fs]
st = os.path.getmtime(f'{d}/arm_env.txt')
print(os.path.basename(d), 'per-iteration s:', ' '.join(f'it{i}={x:.1f}' for i, x in enumerate([t[0]-st] + [t[i]-t[i-1] for i in range(1, len(t))])))
E
  grep -a -E "WALL_SECONDS|EXIT_CODE" $D/run.log | tr '\n' ' '; echo
  bash $T/tools/clean_run.sh $D > /dev/null
}
run_arm a2on-1
run_arm a2off-1 RELION_A2_BATCH=0
run_arm a2on-2
echo SEQ6_DONE
