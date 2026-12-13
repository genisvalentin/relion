#!/bin/bash
# A2 slice 2b-1 FIX-RIB-30K A/B (one run each, CPU governor EPP=performance): base = builds/I56 (opt/int3 src), cand = builds/A2w.
# Order base-r1, a2w-r1. Each run: AC check, both locks, runmon, postproc_rib30k, then run_it*.mrc deleted.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/A2w/rib
for spec in base-r1:I56 a2w-r1:A2w; do
  name=${spec%%:*}; b=${spec#*:}; D=$O/$name
  [[ -e $D ]] && { echo "$D exists"; continue; }
  [[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline, abort"; exit 3; }
  mkdir -p $D; cp $T/builds/$b/source.sha $D/; (cd $T/builds/$b && sha256sum -c executables.sha256) > $D/exe_check.txt
  cat /sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference > $D/cpu_epp.txt
  ( for v in ${!RELION_@}; do unset "$v"; done; unset GPU_LOCK_ALLOW_BUSY
    flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env RELION_BIN=$T/builds/$b/bin OUTDIR=$D/run \
      LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 bash -c "bash $T/tools/runmon.sh $D/runmon.csv \$\$ & m=\$!; bash $T/fixtures/RIB30K.sh; rc=\$?; kill \$m; exit \$rc" ) > $D/run.log 2>&1
  echo "$name $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/run.log | tr '\n' ' ')"
  bash $T/tools/postproc_rib30k.sh $D/run > $D/postproc.txt 2>&1; cat $D/postproc.txt
  find $D/run -name 'run_it*.mrc' -print -delete >> $O/deleted_files.txt
done
python3 $T/tools/fsc_metrics.py --gate $O/base-r1/run $O/a2w-r1/run
