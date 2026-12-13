#!/bin/bash
# X10 work packages, session 3: L2 parity (G3 global order 3, L5 local order 5; sub1000, --iter 1, relion_refine, j4)
# of each opt-in candidate against the base binary (builds/BP8 = a2456f26), scored with tools/compare_runs.py
# (POL-GATES L2: poses identical, map FSC 1.0, dpmax <= 4.5e-4, dloglik <= 0.1).
set -u
T=/opt/relion-opt-tools/testbed; W=$T/runs/X10/wp; O=$W/l2
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
mkdir -p $O
l2() { # name build regime env...
  local name=$1 build=$2 reg=$3; shift 3; local D=$O/$name-$reg
  rm -rf $D; mkdir -p $D; echo "$build $reg $*" > $D/arm.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$build/bin OUTDIR=$D/run OPENBLAS_NUM_THREADS=1 \
      bash $T/gpu_lock.sh bash $T/fixtures/regimes/$reg.sh > $D/run.log 2>&1 )
  echo "$name-$reg: $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log)"
}
cmp() { # cand regime
  local A=$O/base-$2/run B=$O/$1-$2/run
  python3 $T/tools/compare_runs.py $A/run_it001_data.star $B/run_it001_data.star --sym C1 \
    --mapA $A/run_it001_class001.mrc --mapB $B/run_it001_class001.mrc --json $O/$1-$2/compare.json > $O/$1-$2/compare.txt 2>&1
  echo "== $1 $2"; grep -a -i -E "identical|angle|shift|pmax|loglik|fsc" $O/$1-$2/compare.txt | head -12
}
for reg in G3 L5; do
  l2 base BP8   $reg
  l2 h8   H8    $reg RELION_H8_LAZY=1
  l2 h7   H7S1  $reg RELION_H7_BPSTREAM=1
  l2 i38  I38S1 $reg RELION_I38_TEX2=1
  l2 base2 BP8  $reg
done
for reg in G3 L5; do for c in h8 h7 i38 base2; do cmp $c $reg; done; done
python3 - <<'E'
import pathlib
for p in pathlib.Path('/opt/relion-opt-tools/testbed/runs/X10/wp/l2').rglob('*'):
    if p.is_file() and p.suffix in ('.mrc', '.mrcs'): p.unlink()
E
echo SEQ3_DONE
