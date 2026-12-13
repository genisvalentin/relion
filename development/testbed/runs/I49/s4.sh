#!/bin/bash
# I49-S4 qualification (builds/I49c @ wp/I49-s4): same-binary arms on FIX-BG-L3.
#  base = opt/int6 @ 1ef32cd1 behaviour (RELION_I49_SEMNARROW=0 RELION_I49_SYMSEAM=0 RELION_I49_WRITERPOOL=0), cand = defaults.
#  1. check arm: RELION_I49_SYMSEAM=2 (old and new seam removal, compared) + RELION_I49_WRITERCHECK=1 (recycled vs fresh image bytes)
#  2. ABBA base/cand/cand/base + timers arm; gates.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/I49/s4; B=I49c
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
if [[ ${SKIP_BUILD:-0} != 1 ]]; then
  bash $T/runs/X10/wp/build_wp.sh $B > $O/build.out 2>&1; tail -1 $O/build.out
  grep -q BUILD_OK $O/build.out || { echo BUILD_FAILED; grep -m5 -i " error" $T/builds/$B/build.log; exit 2; }
fi
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
BASE="RELION_I49_SEMNARROW=0 RELION_I49_SYMSEAM=0 RELION_I49_WRITERPOOL=0"
run_arm() { # name env...
  local name=$1; shift; local D=$O/bg/$name
  rm -rf $D; mkdir -p $D; echo "$B $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star') itmaps=$(ls $D/run | grep -c '^run_it0.*_half[12]_class001.mrc')"
}
echo "== 1. check arm"
run_arm chk RELION_I49_SYMSEAM=2 RELION_I49_WRITERCHECK=1
echo "seam checks: $(grep -a -c '^I49_SYMSEAM_CHECK' $O/bg/chk/run.log) total, not identical: $(grep -a '^I49_SYMSEAM_CHECK' $O/bg/chk/run.log | grep -c 'identical=0')"
grep -a '^I49_SYMSEAM_CHECK' $O/bg/chk/run.log | sort | uniq -c | head -8
echo "writer checks: $(grep -a -c '^I49_WRITER_CHECK' $O/bg/chk/run.log) total, not identical: $(grep -a '^I49_WRITER_CHECK' $O/bg/chk/run.log | grep -c 'identical=0')"
echo "== 2. ABBA"
run_arm base-1 $BASE
run_arm cand-1 RELION_I49_DUMMY=1
run_arm cand-2 RELION_I49_DUMMY=1
run_arm base-2 $BASE
run_arm tim    RELION_MSTEP_TIMERS=1
for a in base-1 cand-1 cand-2 base-2; do bash $T/tools/postproc.sh $O/bg/$a/run > /dev/null 2>&1; done
echo "gate vs session base-1:"; python3 $T/tools/fsc_metrics.py --gate $O/bg/base-1/run $O/bg/cand-1/run $O/bg/cand-2/run $O/bg/base-2/run
echo "gate vs pinned v1 baseline:"; python3 $T/tools/fsc_metrics.py --gate $T/runs/L3/baseline_pad1 $O/bg/cand-1/run $O/bg/cand-2/run
echo "== timers (tim arm, rank 1)"
grep -a "^MSTEP rank=1" $O/bg/tim/run.log | sed 's/^MSTEP rank=1 //' | grep -v "^P:  TIMING_\|^i49: \|^BP: "
for a in base-1 cand-1; do echo "$a sampling: $(grep -a -c 'Expectation iteration' $O/bg/$a/run.log) E-iterations"; done
cmp -s <(grep -h "rlnHealpixOrder\|rlnPsiStep\|rlnOffsetRange\|rlnOffsetStep" $O/bg/base-1/run/run_it0*_sampling.star) <(grep -h "rlnHealpixOrder\|rlnPsiStep\|rlnOffsetRange\|rlnOffsetStep" $O/bg/cand-1/run/run_it0*_sampling.star) && echo "sampling schedule identical base-1 vs cand-1" || echo "sampling schedule differs base-1 vs cand-1"
bash $T/tools/clean_run.sh $O/bg/* > /dev/null
echo I49_S4_DONE
