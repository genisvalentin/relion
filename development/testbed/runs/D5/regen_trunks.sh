#!/bin/bash
# Regenerate the HA-50K / RIB-30K native fork checkpoints (it003) that runs/D4/global/trunk/* no
# longer holds (their it003 half maps were deleted by the D4 cleanup). Same recorded native command
# line (line 2 of the trunk's run_it003_optimiser.star), same build (builds/D5), --iter 3, fresh
# output under runs/D5/trunk_regen/<sp>/run/run. The originals are never touched.
set -eu
T=/opt/relion-opt-tools/testbed; B=$T/builds/D5; R=$T/runs/D5/trunk_regen
for sp in "$@"; do
  case $sp in
    ha) PROJ=$T/datasets/EMPIAR-10097/50k
        FLAGS="--auto_refine --split_random_halves --i $T/runs/EMPIAR-10097/baseline-50k-r1/subset.star --ref reference.mrc --firstiter_cc --ini_high 30 --dont_combine_weights_via_disc --pool 30 --pad 1 --ctf --particle_diameter 180 --flatten_solvent --zero_mask --oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 --offset_range 5 --offset_step 2 --sym C3 --low_resol_join_halves 40 --norm --scale --j 4 --gpu 0 --random_seed 1" ;;
    rib) PROJ=$T/datasets/EMPIAR-10028/30k
        FLAGS="--auto_refine --split_random_halves --i $T/runs/EMPIAR-10028/baseline-30k-r1/subset.star --ref reference.mrc --firstiter_cc --ini_high 60 --dont_combine_weights_via_disc --pool 30 --pad 1 --ctf --particle_diameter 360 --flatten_solvent --zero_mask --oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 --offset_range 5 --offset_step 2 --sym C1 --low_resol_join_halves 40 --norm --scale --j 4 --gpu 0 --random_seed 1" ;;
    *) echo "bad specimen $sp"; exit 1 ;;
  esac
  mkdir -p $R/$sp/run $R/$sp/tmp
  ( cd "$PROJ"; unset GPU_LOCK_ALLOW_BUSY
    flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" env TMPDIR=$R/$sp/tmp OPENBLAS_NUM_THREADS=1 \
      LD_LIBRARY_PATH=/opt/cuda/current/lib64 bash -c "cd $PROJ; t0=\$(date +%s.%N); rc=0; \
      mpirun --allow-run-as-root -n 3 $B/bin/relion_refine_mpi --o $R/$sp/run/run $FLAGS --iter 3 || rc=\$?; \
      echo WALL_SECONDS \$(python3 -c \"print(round(\$(date +%s.%N) - \$t0, 1))\"); echo EXIT_CODE \$rc" ) \
    > $R/$sp/run.log 2>&1
  git -C $T/src/wt/D5 rev-parse HEAD > $R/$sp/source.sha
  echo "$FLAGS" > $R/$sp/flags.txt
  grep -q "EXIT_CODE 0" $R/$sp/run.log && echo "regen $sp OK"
done
