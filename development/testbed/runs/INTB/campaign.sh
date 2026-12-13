#!/usr/bin/env bash
# Big-box candidate wp/int-bb (builds/INTB) = opt/int3 + BB1/BB2/BB3/BB6/BB7 (+ prof timers, replay hook).
# Same binary: off = all BB switches off (= previous head behaviour), on = defaults.
# 1) build  2) BB1 self-check on local regimes  3) L2 parity G3 RG3 RE2 L5 RL5 (2 reps)  4) BG L3 off,on,on,off
# 5) final-iteration replay off,on,on,off  6) FIX-RIB-30K off,on + FSC gate  7) delete per-iteration maps.
set -uo pipefail
unset TMPDIR
T=/opt/relion-opt-tools/testbed; R=$T/runs/INTB; S=$T/src/wt/I56-int3/tests; BB=$T/runs/BIGBOX
OFF=RELION_BB1_CULL=0,RELION_BB2_DLL_CACHE=0,RELION_BB3_SPARSE=0,RELION_BB6_AFFINITY=0,RELION_BB7_BPAGG=0
mkdir -p $R/parity $R/l3 $R/rib $R/replay
sed 's#src/wt/INTA#src/wt/INTB#; s#builds/INTA#builds/INTB#; s#wp/int-a#wp/int-bb#; s#Build builds/INTA#Build builds/INTB#' $T/runs/INTA/build_inta.sh > $R/build_intb.sh; chmod +x $R/build_intb.sh
bash $R/build_intb.sh 2>&1 | tail -2
cp $T/runs/A7/parity/a2_runs.sh $T/runs/A7/parity/score.sh $T/runs/A7/parity/*.py $R/parity/
cd $R/parity
bash a2_runs.sh $PWD/check "L5 RL5 RE2" 1 chk@builds/INTB:RELION_BB1_CHECK=1
grep -a -l "BB1_CHECK" check/*/chk/rep1/regime.log 2>/dev/null && echo "BB1_CHECK FAILED" || echo "BB1_CHECK clean: $(grep -a -h EXIT_CODE check/*/chk/rep1/regime.log | tr '\n' ' ')"
bash a2_runs.sh $PWD "G3 RG3 RE2 L5 RL5" 2 off@builds/INTB:$OFF on@builds/INTB
bash score.sh $PWD G3 RG3 RE2 L5 RL5 > score.md 2>&1
python3 -c "
import pathlib
for p in pathlib.Path('$R/parity').rglob('*.mrc'): p.unlink()"
echo PARITY_DONE
[[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline, abort"; exit 3; }
cat /sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference > $R/cpu_epp.txt
REF=$T/runs/I56/l3/j4off-r1/run
C=$R/l3
[[ -f $C/summary.md ]] || echo "| run | updates | schedule | wall_s | fsc0143_A | fsc05_A | mean_fsc_60_120 | d0143 | d05 | dmean | gate 0.10 | strict |" > $C/summary.md
bash $S/i56_l3_layout.sh builds/INTB $REF $C off-r1:4:$OFF
bash $S/i56_l3_layout.sh builds/INTB $REF $C on-r1:4:RELION_STAGE_TIMERS=0
bash $S/i56_l3_layout.sh builds/INTB $REF $C on-r2:4:RELION_STAGE_TIMERS=0
bash $S/i56_l3_layout.sh builds/INTB $REF $C off-r2:4:$OFF
python3 -c "
import pathlib
for p in pathlib.Path('$C').rglob('run_it*.mrc'): p.unlink()"
echo L3_DONE
for x in off-1 on-1 on-2 off-2; do
  case $x in off*) ev="${OFF//,/ }";; *) ev="";; esac
  bash $BB/replay.sh $R/replay/$x INTB plain $ev
done
echo REPLAY_DONE
O=$R/rib
for spec in "off:${OFF//,/ }" "on:RELION_STAGE_TIMERS=0"; do
  name=${spec%%:*}; ev=${spec#*:}; D=$O/$name
  [[ -e $D ]] && { echo "$D exists"; continue; }
  [[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline, abort"; exit 3; }
  mkdir -p $D; cp $T/builds/INTB/source.sha $D/; echo "$ev" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done; unset GPU_LOCK_ALLOW_BUSY
    flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env $ev RELION_BIN=$T/builds/INTB/bin OUTDIR=$D/run \
      LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 bash -c "bash $T/tools/runmon.sh $D/runmon.csv \$\$ & m=\$!; bash $T/fixtures/RIB30K.sh; rc=\$?; kill \$m; exit \$rc" ) > $D/run.log 2>&1
  echo "rib-$name $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/run.log | tr '\n' ' ')"
  bash $T/tools/postproc_rib30k.sh $D/run > $D/postproc.txt 2>&1; cat $D/postproc.txt
  python3 -c "
import pathlib
for p in pathlib.Path('$D/run').glob('run_it*.mrc'): p.unlink()"
done
python3 $T/tools/fsc_metrics.py --gate $O/off/run $O/on/run
echo ALL_DONE
