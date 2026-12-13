#!/bin/bash
# A8 "is rescoring needed?" campaign on builds/A8 (= relion-opt-v8 + RELION_A8_NORESCORE diagnostic switch, d6387bd4).
# Arms (same binary, env only):  t30 = v8 default (TF32 + exact W=30 window + FP32 speed policy)
#   tn = RELION_A8_NORESCORE=1 (TF32 everywhere, no rescoring)   f = RELION_A0_TF32=0 (FP32 GEMM + near-minimum rescoring)
#   census only: d = exact direct form for EVERY entry (RELION_A0_TF32=0, window 1e30 -> whole-slice rescoring),
#                fn = RELION_A2_RESCORE=0 (FP32 expanded form, no rescoring)
# 0 TF32 conversion probe | 1 census dumps (L2 G3 RG3 RE2) | 2 L2 parity + E-step timing (2 reps, interleaved)
# 3 FIX-TRPV5-50K: trunk it0-it1 (maps kept) -> it2 replays: timed t30/tn/tn/t30, dump runs d/tn/fn, nsys t30/tn
# 4 FIX-BG-L3: warm, t30, tn, tn, t30 -> postprocess + FSC gates | 5 offline census analysis (after all timed work)
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/A8; B=$T/builds/A8
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $B && sha256sum -c --quiet executables.sha256) || exit 4
grep -q '^d6387bd4' $B/source.sha || { echo "unexpected source $(cat $B/source.sha)"; exit 5; }
D_ENV="RELION_A0_TF32=0 RELION_A2_RESCORE_WINDOW=1e30"; TN_ENV="RELION_A8_NORESCORE=1"; FN_ENV="RELION_A2_RESCORE=0"

echo "== 0 TF32 probe"
( cd $O && /opt/cuda/current/bin/nvcc -O2 -arch=sm_89 -o tf32_round tf32_round.cu -lcublas && \
  flock /tmp/relion-opt-build-or-bench.lock bash $T/gpu_lock.sh ./tf32_round ) > $O/tf32_round.out 2>&1
cat $O/tf32_round.out

echo "== 1 census"
census() { # regime arm env...
  local R=$1 a=$2; shift 2; local d=$O/census/$R/$a
  mkdir -p $d/dump $d/tmp
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_A2_DUMP_DIR=$d/dump RELION_A2_DUMP_MAX=5000 RELION_BIN=$B/bin \
      OUTDIR=$d/run TMPDIR=$d/tmp bash $T/gpu_lock.sh bash $T/fixtures/regimes/$R.sh > $d/regime.log 2>&1 )
  echo "census $R $a: $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $d/regime.log | tr '\n' ' ') dumps=$(ls $d/dump | wc -l) $(grep -a '^A0_TF32' $d/regime.log)"
  find $d -name '*.mrcs' -delete; find $d -name '*.mrc' -delete; rm -rf $d/tmp
}
for R in G3 RG3 RE2; do
  census $R d $D_ENV; census $R tn $TN_ENV; census $R fn $FN_ENV
done

echo "== 2 L2 parity + timing"
bash $T/runs/A0/parity/a2_runs.sh $O/parity "G3 RG3 RE2" 2 t30@builds/A8 tn@builds/A8:$TN_ENV f@builds/A8:RELION_A0_TF32=0 > $O/parity.out 2>&1
cat $O/parity/results.tsv

echo "== 3 TRPV5"
TR=$O/trpv5/trunk; mkdir -p $TR
cat $T/datasets/EMPIAR-10256/subset50k.mrcs > /dev/null
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env EXTRA_FLAGS="--auto_iter_max 1" RELION_BIN=$B/bin OUTDIR=$TR/run \
    bash $T/gpu_lock.sh bash $T/fixtures/TRPV5-50K.sh > $TR/run.log 2>&1 )
echo "trunk: $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $TR/run.log | tr '\n' ' ') $(ls $TR/run | grep -c 'run_it001_half._class001.mrc') it001 half maps"
cd $T/runs/TRPV5P
for a in t30-1 tn-1 tn-2 t30-2; do
  e=""; [[ $a == tn-* ]] && e=$TN_ENV
  echo -n "it2 $a: "; TRUNK=$TR CKPT=1 FINAL=0 KEEP=1 bash replay.sh $O/trpv5/it2/$a A8 plain $e
  grep -a '^A0_TF32' $O/trpv5/it2/$a/run.log | head -2 | tr '\n' ' '; echo
done
for a in d fn tn; do
  case $a in d) e=$D_ENV;; tn) e=$TN_ENV;; fn) e=$FN_ENV;; esac
  mkdir -p $O/trpv5/dump/$a
  echo -n "it2 dump $a: "; TRUNK=$TR CKPT=1 FINAL=0 bash replay.sh $O/trpv5/dumprun/$a A8 plain $e RELION_A2_DUMP_DIR=$O/trpv5/dump/$a RELION_A2_DUMP_MAX=600
done
for a in t30 tn; do
  e=""; [[ $a == tn ]] && e=$TN_ENV
  echo -n "it2 nsys $a: "; TRUNK=$TR CKPT=1 FINAL=0 bash replay.sh $O/trpv5/nsys/$a A8 nsys $e
done

echo "== 4 BG L3"
run_bg() { # name env...
  local name=$1; shift; local D=$O/bg/$name
  mkdir -p $D; echo "$*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "bg $name: $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) $(grep -a 'Final resolution' $D/run.log | sed 's/.*is: //') iters=$(ls $D/run | grep -c '_half1_model.star') $(grep -a '^A0_TF32' $D/run.log | head -1)"
  bash $T/tools/clean_run.sh $D > /dev/null
}
run_bg warm
run_bg t30-1
run_bg tn-1 $TN_ENV
run_bg tn-2 $TN_ENV
run_bg t30-2
for a in t30-1 tn-1 tn-2 t30-2; do bash $T/tools/postproc.sh $O/bg/$a/run; done
echo "gate vs session t30-1:"; python3 $T/tools/fsc_metrics.py --gate $O/bg/t30-1/run $O/bg/tn-1/run $O/bg/tn-2/run $O/bg/t30-2/run
echo "gate vs pinned v1 baseline:"; python3 $T/tools/fsc_metrics.py --gate $T/runs/L3/baseline_pad1 $O/bg/tn-1/run $O/bg/tn-2/run $O/bg/t30-1/run $O/bg/t30-2/run
bash $T/tools/clean_run.sh $O/bg/* > /dev/null

echo "== 5 census analysis"
python3 $O/census.py $O/census G3 RG3 RE2 > $O/census_l2.md 2>&1; cat $O/census_l2.md
python3 $O/census.py $O/trpv5/dump . > $O/census_trpv5.md 2>&1; cat $O/census_trpv5.md
echo SEQ_A8_DONE
