#!/usr/bin/env bash
# A7 slice 1 timing, same binary builds/A7: off = RELION_A7_LT=0, on = default (+ shape log).
# BG L3 (I56 harness, n3/j4): off-r1, on-r1, on-r2, off-r2. Then FIX-RIB-30K: off, on. Intermediate maps deleted.
set -uo pipefail
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/I56-int3/tests; C=$T/runs/A7/l3
REF=$T/runs/I56/l3/j4off-r1/run
mkdir -p $C
[[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline, abort"; exit 3; }
cat /sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference > $C/cpu_epp.txt
[[ -f $C/summary.md ]] || echo "| run | updates | schedule | wall_s | fsc0143_A | fsc05_A | mean_fsc_60_120 | d0143 | d05 | dmean | gate 0.10 | strict |" > $C/summary.md
bash $S/i56_l3_layout.sh builds/A7 $REF $C off-r1:4:RELION_A7_LT=0
bash $S/i56_l3_layout.sh builds/A7 $REF $C on-r1:4:RELION_A7_LT_LOG=1
bash $S/i56_l3_layout.sh builds/A7 $REF $C on-r2:4:RELION_A7_LT_LOG=1
bash $S/i56_l3_layout.sh builds/A7 $REF $C off-r2:4:RELION_A7_LT=0
python3 - <<'E'
import pathlib
n=0
for p in pathlib.Path('/opt/relion-opt-tools/testbed/runs/A7/l3').rglob('run_it*.mrc'): p.unlink(); n+=1
print('deleted', n, 'per-iteration maps')
E
echo L3_DONE
# RIB-30K
O=$T/runs/A7/rib
for spec in off:RELION_A7_LT=0 on:RELION_A7_LT_LOG=1; do
  name=${spec%%:*}; ev=${spec#*:}; D=$O/$name
  [[ -e $D ]] && { echo "$D exists"; continue; }
  [[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline, abort"; exit 3; }
  mkdir -p $D; cp $T/builds/A7/source.sha $D/; echo "$ev" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done; unset GPU_LOCK_ALLOW_BUSY
    flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env $ev RELION_BIN=$T/builds/A7/bin OUTDIR=$D/run \
      LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 bash -c "bash $T/tools/runmon.sh $D/runmon.csv \$\$ & m=\$!; bash $T/fixtures/RIB30K.sh; rc=\$?; kill \$m; exit \$rc" ) > $D/run.log 2>&1
  echo "rib-$name $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/run.log | tr '\n' ' ')"
  bash $T/tools/postproc_rib30k.sh $D/run > $D/postproc.txt 2>&1; cat $D/postproc.txt
  python3 -c "
import pathlib
for p in pathlib.Path('$D/run').glob('run_it*.mrc'): p.unlink()"
done
python3 $T/tools/fsc_metrics.py --gate $O/off/run $O/on/run
echo ALL_DONE
