#!/bin/bash
# H12 phase census (diagnostic, untraced): one FIX-BG-L3 run on builds/$B with RELION_MSTEP_TIMERS=1 (serial phases,
# E-step set-up/teardown) and RELION_STAGE_TIMERS=1 (per-stage wall summed over worker threads), --j ${J:-8}.
set -u
T=/opt/relion-opt-tools/testbed; B=${B:-FD2}; O=${O:-$T/runs/H12/phases}; J=${J:-8}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
rm -rf $O; mkdir -p $O
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env NTHREADS=$J RELION_MSTEP_TIMERS=1 RELION_STAGE_TIMERS=1 \
    RELION_BIN=$T/builds/$B/bin OUTDIR=$O/run timeout 1200 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $O/run.log 2>&1 )
echo "phases $(grep -a WALL_SECONDS $O/run.log) $(grep -a EXIT_CODE $O/run.log) build $B $(cat $T/builds/$B/source.sha)"
grep -a "^MSTEP" $O/run.log | sort -t' ' -k2,2 -k4,4nr > $O/mstep.txt
bash $T/tools/clean_run.sh $O > /dev/null
echo PHASES_DONE
