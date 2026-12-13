#!/bin/bash
# H12 kernel profile: Nsight Compute on the L5 regime (local search, order 5, 1000 particles, j4) with builds/$B.
# Profiles a sample of the four heavy local-search kernels after the first $SKIP matches, writes $O/l5.ncu-rep and a
# CSV of the key metrics. Diagnostic only (kernels are serialised and replayed: no timing value for the wall).
set -u
T=/opt/relion-opt-tools/testbed; B=${B:-H7S10}; O=${O:-$T/runs/H12/ncu}
SKIP=${SKIP:-400}; COUNT=${COUNT:-32}
KRE=${KRE:-"diff2_coarse_v3_kernel|backproject3D_bp8|diff2_fine_pre|wavg_tiled"}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O; rm -rf $O/run
NCU="/opt/cuda/current/bin/ncu --target-processes all -k regex:($KRE) -s $SKIP -c $COUNT \
 --section SpeedOfLight --section Occupancy --section LaunchStats --section MemoryWorkloadAnalysis \
 --section ComputeWorkloadAnalysis --section WarpStateStats --section SchedulerStats --section SourceCounters \
 -o $O/l5 -f"
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env LAUNCH="$NCU" RELION_BIN=$T/builds/$B/bin OUTDIR=$O/run NTHREADS=4 \
    OPENBLAS_NUM_THREADS=1 timeout 1800 bash $T/gpu_lock.sh bash $T/fixtures/regimes/L5.sh > $O/regime.log 2>&1 )
grep -a -E "WALL_SECONDS|EXIT_CODE|==PROF==.*(Error|error)" $O/regime.log | head -5
/opt/cuda/current/bin/ncu --import $O/l5.ncu-rep --csv --page raw > $O/l5_raw.csv 2>/dev/null
/opt/cuda/current/bin/ncu --import $O/l5.ncu-rep --page details > $O/l5_details.txt 2>/dev/null
wc -l $O/l5_raw.csv $O/l5_details.txt
bash $T/tools/clean_run.sh $O > /dev/null
echo NCU_DONE
