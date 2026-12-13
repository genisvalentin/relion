#!/bin/bash
# Current-head (opt/int3 18f23ed4 = builds/A2w) attribution for the A/B upper-bound screens.
# Per regime: (1) plain run with RELION_STAGE_TIMERS=1 (wall + stage timers), (2) nsys -t cuda kernel/memcpy sums.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/HEADPROF; B=$T/builds/A2w/bin; NS=/opt/cuda/current/bin/nsys
for R in ${REGIMES:-G3 RG3 RE2 L5 RL5}; do
  for mode in timers nsys; do
    D=$O/$R/$mode; rm -rf $D; mkdir -p $D
    if [[ $mode == nsys ]]; then L="$NS profile -t cuda -s none --cpuctxsw=none -o $D/prof -f true"; E=""; else L=""; E="RELION_STAGE_TIMERS=1"; fi
    ( flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env $E RELION_BIN=$B OUTDIR=$D/run LAUNCH="$L" \
        LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 bash $T/fixtures/regimes/$R.sh ) > $D/regime.log 2>&1
    echo "$R $mode $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/regime.log | tr '\n' ' ')"
    if [[ $mode == nsys ]]; then
      (cd $D && $NS stats -q --report cuda_gpu_kern_sum,cuda_gpu_mem_time_sum,cuda_api_sum --format csv -o stats prof.nsys-rep > /dev/null 2>&1; rm -f prof.sqlite)
    fi
    find $D/run -name '*.mrc' -delete
  done
done
