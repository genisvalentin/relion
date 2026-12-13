#!/bin/bash
# H7-S6: run-to-run floor of L2 regime outputs (same binary, same env twice) to judge base-vs-fiber differences.
# usage: floor.sh REGIME ENV...   (outputs l2floor/<REGIME>/{r1,r2})
set -u
T=/opt/relion-opt-tools/testbed; R=$1; shift; O=$T/runs/H7/s6/l2floor/$R; B=${B:-H7F}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
for arm in r1 r2; do
  D=$O/$arm; rm -rf $D; mkdir -p $D
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run OPENBLAS_NUM_THREADS=1 \
      timeout 900 bash $T/gpu_lock.sh bash $T/fixtures/regimes/$R.sh > $D/regime.log 2>&1 )
  echo "$R $arm $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/regime.log | tr '\n' ' ')"
done
python3 $T/runs/H7/s6/pose_ident.py $O/r1/run/run_it001_data.star $O/r2/run/run_it001_data.star
