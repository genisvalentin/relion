#!/bin/bash
# I49-S2/S3 qualification (builds/I49b @ wp/I49-s2): same-binary arms.
#  base = opt/int6 behaviour (RELION_I49_REFBUILD=0 RELION_I49_SYMM=0 RELION_I49_ASYNCWRITE=0), cand = defaults.
#  1. BG L3 check run: RELION_I49_SYMM=2 (bitwise GPU vs host symmetrisation every iteration) + timers; map files complete.
#  2. L2 G3/RE2: base vs cand (poses, maps at the floor).
#  3. BG L3 ABBA base/cand/cand/base + timers arm; gates.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/I49/s2; B=I49b
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
if [[ ${SKIP_BUILD:-0} != 1 ]]; then
  bash $T/runs/X10/wp/build_wp.sh I49b > $O/build.out 2>&1; tail -1 $O/build.out
  grep -q BUILD_OK $O/build.out || { echo BUILD_FAILED; grep -m5 -i " error" $T/builds/I49b/build.log; exit 2; }
fi
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
BASE="RELION_I49_REFBUILD=0 RELION_I49_SYMM=0 RELION_I49_ASYNCWRITE=0"
run_arm() { # name env...
  local name=$1; shift; local D=$O/bg/$name
  rm -rf $D; mkdir -p $D; echo "$B $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  local nmaps=$(ls $D/run | grep -c '^run_it0.*_half[12]_class001.mrc'); local sizes=$(stat -c %s $D/run/run_it0*_half[12]_class001.mrc 2>/dev/null | sort -u | tr '\n' ' ')
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star') itmaps=$nmaps sizes=[$sizes] i49msgs=$(grep -a -c '^I49:' $D/run.log)"
}
echo "== 1. BG L3 symmetrisation check run"
run_arm chk RELION_I49_SYMM=2 RELION_MSTEP_TIMERS=1
grep -a "^I49_SYMM_CHECK" $O/bg/chk/run.log | awk '{print $2, $5, $6, $7, $8, $9}' | sort | uniq -c | head -8
echo "== 2. L2 parity"
for R in G3 RE2; do
  for arm in base cand; do
    D=$O/l2/$R/$arm; rm -rf $D; mkdir -p $D
    E="RELION_I49_DUMMY=1"; [[ $arm == base ]] && E="$BASE"
    ( for v in ${!RELION_@}; do unset "$v"; done
      flock /tmp/relion-opt-build-or-bench.lock env $E RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run OPENBLAS_NUM_THREADS=1 \
        bash $T/gpu_lock.sh bash $T/fixtures/regimes/$R.sh > $D/regime.log 2>&1 )
    echo "$R $arm $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/regime.log | tr '\n' ' ')"
  done
  A=$O/l2/$R/base/run; Bn=$O/l2/$R/cand/run
  python3 $T/tools/compare_runs.py $A/run_it001_data.star $Bn/run_it001_data.star 2>&1 | grep -E "Shift difference|LogLik" | head -3
  cmp -s $A/run_it001_class001.mrc $Bn/run_it001_class001.mrc && echo "  map bytes identical" || python3 - $A/run_it001_class001.mrc $Bn/run_it001_class001.mrc <<'E'
import sys, numpy as np
def rd(f):
    with open(f, 'rb') as fh:
        h = np.frombuffer(fh.read(1024), dtype=np.int32); nx, ny, nz = h[0], h[1], h[2]; ext = h[23]
        fh.seek(1024 + ext); return np.frombuffer(fh.read(), dtype=np.float32).reshape(nz, ny, nx)
a, b = rd(sys.argv[1]), rd(sys.argv[2]); d = np.abs(a.astype(np.float64) - b)
print(f'  map max|diff| {d.max():.3e}  rel {d.max()/np.abs(a).max():.3e}  identical voxels {np.mean(d == 0)*100:.2f}%')
E
done
echo "== 3. BG L3 ABBA"
run_arm base-1 $BASE
run_arm cand-1 RELION_I49_DUMMY=1
run_arm cand-2 RELION_I49_DUMMY=1
run_arm base-2 $BASE
run_arm tim    RELION_MSTEP_TIMERS=1
for a in base-1 cand-1 cand-2 base-2; do bash $T/tools/postproc.sh $O/bg/$a/run > /dev/null 2>&1; done
echo "gate vs session base-1:"; python3 $T/tools/fsc_metrics.py --gate $O/bg/base-1/run $O/bg/cand-1/run $O/bg/cand-2/run $O/bg/base-2/run
echo "gate vs pinned v1 baseline:"; python3 $T/tools/fsc_metrics.py --gate $T/runs/L3/baseline_pad1 $O/bg/cand-1/run $O/bg/cand-2/run
echo "== serial-phase timers (tim arm, rank 1)"
grep -a "^MSTEP rank=1" $O/bg/tim/run.log | sed 's/^MSTEP rank=1 //' | grep -v "^P:  TIMING_\(GRID\|PAD\|CENTER\|POW\)"
bash $T/tools/clean_run.sh $O/bg/* $O/l2/*/* > /dev/null
echo I49_S2_DONE
