#!/bin/bash
# I59 qualification (builds/I59 @ wp/I59-serial): same-binary arms; base = all I59 switches off (= opt/int6 @ ea7a05a8).
#  1. BG L3 check arm (ACCASYNC=2, SIGMAPAR=2): bitwise comparisons of the deferred estimate and the parallel sigma2 sums
#  2. L2 G3/RE2 parity base vs cand
#  3. FIX-BG-L3 ABBA + timer arm; gates; itercmp
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/I59/q; B=I59
V=/workspace/projects/RELION-opt/RELION-CUDA-Development
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
if [[ ${SKIP_BUILD:-0} != 1 ]]; then
  bash $T/runs/X10/wp/build_wp.sh $B > $O/build.out 2>&1; tail -1 $O/build.out
  grep -q BUILD_OK $O/build.out || { echo BUILD_FAILED; grep -m5 -i " error" $T/builds/$B/build.log; exit 2; }
fi
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
BASE="RELION_I59_ACCASYNC=0 RELION_I59_SIGMAPAR=0"
run_arm() { # name env...
  local name=$1; shift; local D=$O/bg/$name
  rm -rf $D; mkdir -p $D; echo "$B $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star')"
}
echo "== 1. check arm"
run_arm check RELION_I59_ACCASYNC=2 RELION_I59_SIGMAPAR=2
grep -a -o "I59_SIGMAPAR_CHECK bitwise_identical=[01]" $O/bg/check/run.log
echo "deferred iterations: $(grep -a -c 'I59_ACC_CHECK' $O/bg/check/run.log), identical: $(grep -a -c 'I59_ACC_CHECK.*bitwise_identical=1' $O/bg/check/run.log)"
grep -a -o "I59_ACC_CHECK iter=[0-9]* bitwise_identical=[01]" $O/bg/check/run.log | awk '{print $2"/"$3}' | tr '\n' ' '; echo
grep -a -m3 "BUG (testbed I59)" $O/bg/check/run.log
echo "== 2. L2 parity"
for R in G3 RE2; do
  for arm in base cand; do
    D=$O/l2/$R/$arm; rm -rf $D; mkdir -p $D
    E="RELION_I59_DUMMY=1"; [[ $arm == base ]] && E="$BASE"
    ( for v in ${!RELION_@}; do unset "$v"; done
      flock /tmp/relion-opt-build-or-bench.lock env $E RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run OPENBLAS_NUM_THREADS=1 \
        bash $T/gpu_lock.sh bash $T/fixtures/regimes/$R.sh > $D/regime.log 2>&1 )
    echo "$R $arm $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/regime.log | tr '\n' ' ')"
  done
  A=$O/l2/$R/base/run; Bn=$O/l2/$R/cand/run
  python3 $T/tools/compare_runs.py $A/run_it001_data.star $Bn/run_it001_data.star 2>&1 | grep -E "Shift difference|LogLik|Angular|identical|Max" | head -5
  python3 - $A/run_it001_class001.mrc $Bn/run_it001_class001.mrc <<'E'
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
run_arm cand-1 RELION_I59_DUMMY=1
run_arm cand-2 RELION_I59_DUMMY=1
run_arm base-2 $BASE
run_arm tim-cand RELION_MSTEP_TIMERS=1
for a in check base-1 cand-1 cand-2 base-2; do bash $T/tools/postproc.sh $O/bg/$a/run > /dev/null 2>&1; done
echo "gate vs session base-1:"; python3 $T/tools/fsc_metrics.py --gate $O/bg/base-1/run $O/bg/check/run $O/bg/cand-1/run $O/bg/cand-2/run $O/bg/base-2/run
echo "gate vs pinned v1 baseline:"; python3 $T/tools/fsc_metrics.py --gate $T/runs/L3/baseline_pad1 $O/bg/cand-1/run $O/bg/cand-2/run
echo "== itercmp cand-1 vs base-1, cand-2 vs base-2"
(cd $V/tools && python3 -m relopt itercmp $O/bg/cand-1 $O/bg/base-1 | grep -E "matched_sum|delta|schedules"; python3 -m relopt itercmp $O/bg/cand-2 $O/bg/base-2 | grep -E "matched_sum|delta|schedules")
echo "== timers (tim-cand, rank 1)"
grep -a "^MSTEP rank=1 " $O/bg/tim-cand/run.log | grep -E "init:|run: initialise|angular errors|wsum_model.initZeros|teardown getMdlData|E: expectationSetup|it: expectation" | sed 's/^MSTEP //'
bash $T/tools/clean_run.sh $O/bg/* $O/l2/*/* > /dev/null
echo I59_DONE
