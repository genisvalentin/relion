#!/usr/bin/env bash
# Integration candidate wp/int-a (builds/INTA): same binary, off = head behaviour (RELION_A2_WKERN=0, RELION_A7_LT=0,
# RELION_A0_TF32=0), on = defaults. 1) build  2) L2 parity G3 RG3 RE2 L5 RL5 (2 reps)  3) BG L3 off,on,on,off
# 4) FIX-RIB-30K off,on (AC checked, runmon, postproc, FSC gate)  5) delete per-iteration maps.
set -uo pipefail
T=/opt/relion-opt-tools/testbed; R=$T/runs/INTA; S=$T/src/wt/I56-int3/tests
OFF=RELION_A2_WKERN=0,RELION_A7_LT=0,RELION_A0_TF32=0
mkdir -p $R/parity $R/l3 $R/rib
sed 's#A7#INTA#g; s#a7#inta#g; s#(wp/INTA-lt)#(wp/int-a)#' $T/runs/A7/build_a7.sh > $R/build_inta.sh; chmod +x $R/build_inta.sh
bash $R/build_inta.sh 2>&1 | tail -2
cp $T/runs/A7/parity/a2_runs.sh $T/runs/A7/parity/score.sh $T/runs/A7/parity/*.py $R/parity/
cd $R/parity
bash a2_runs.sh $PWD "G3 RG3 RE2 L5 RL5" 2 off@builds/INTA:$OFF on@builds/INTA:RELION_A7_LT_LOG=1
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
bash $S/i56_l3_layout.sh builds/INTA $REF $C off-r1:4:$OFF
bash $S/i56_l3_layout.sh builds/INTA $REF $C on-r1:4:RELION_A7_LT_LOG=1
bash $S/i56_l3_layout.sh builds/INTA $REF $C on-r2:4:RELION_A7_LT_LOG=1
bash $S/i56_l3_layout.sh builds/INTA $REF $C off-r2:4:$OFF
python3 -c "
import pathlib
for p in pathlib.Path('$C').rglob('run_it*.mrc'): p.unlink()"
echo L3_DONE
O=$R/rib
for spec in "off:${OFF//,/ }" "on:RELION_A7_LT_LOG=1"; do
  name=${spec%%:*}; ev=${spec#*:}; D=$O/$name
  [[ -e $D ]] && { echo "$D exists"; continue; }
  [[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline, abort"; exit 3; }
  mkdir -p $D; cp $T/builds/INTA/source.sha $D/; echo "$ev" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done; unset GPU_LOCK_ALLOW_BUSY
    flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env $ev RELION_BIN=$T/builds/INTA/bin OUTDIR=$D/run \
      LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 bash -c "bash $T/tools/runmon.sh $D/runmon.csv \$\$ & m=\$!; bash $T/fixtures/RIB30K.sh; rc=\$?; kill \$m; exit \$rc" ) > $D/run.log 2>&1
  echo "rib-$name $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/run.log | tr '\n' ' ')"
  bash $T/tools/postproc_rib30k.sh $D/run > $D/postproc.txt 2>&1; cat $D/postproc.txt
  python3 -c "
import pathlib
for p in pathlib.Path('$D/run').glob('run_it*.mrc'): p.unlink()"
done
python3 $T/tools/fsc_metrics.py --gate $O/off/run $O/on/run
echo ALL_DONE
