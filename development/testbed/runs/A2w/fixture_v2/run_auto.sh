#!/bin/bash
# Fixture v2 (2026-12-02): regenerate RIB-30K auto-refine checkpoints from the recorded native command
# line of runs/D4/global/trunk/rib (line 2 of its run_it000_optimiser.star). Build builds/I56
# (source.sha 8eba9985; tree identical to INT3 head e0e71826 apart from a report file). Runs to
# convergence (RELION 5.1 auto-refine ignores --iter); the caller stops it once it001 is written.
# Holds the shared build/bench flock and the GPU lock while running.
set -u
T=/opt/relion-opt-tools/testbed
B=$T/builds/I56
R=$T/runs/A2w/fixture_v2/rib_trunk
PROJ=$T/datasets/EMPIAR-10028/30k
FLAGS="--auto_refine --split_random_halves --i $T/runs/EMPIAR-10028/baseline-30k-r1/subset.star --ref reference.mrc --firstiter_cc --ini_high 60 --dont_combine_weights_via_disc --pool 30 --pad 1 --ctf --particle_diameter 360 --flatten_solvent --zero_mask --oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 --offset_range 5 --offset_step 2 --sym C1 --low_resol_join_halves 40 --norm --scale --j 4 --gpu 0 --random_seed 1"
mkdir -p "$R/run" "$R/tmp"
echo "$FLAGS" > "$R/flags.txt"
unset GPU_LOCK_ALLOW_BUSY
exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" env TMPDIR="$R/tmp" OPENBLAS_NUM_THREADS=1 \
  LD_LIBRARY_PATH=/opt/cuda/current/lib64 bash -c "cd $PROJ; t0=\$(date +%s.%N); rc=0; \
  mpirun --allow-run-as-root -n 3 $B/bin/relion_refine_mpi --o $R/run/run $FLAGS || rc=\$?; \
  echo WALL_SECONDS \$(python3 -c \"print(round(\$(date +%s.%N) - \$t0, 1))\"); echo EXIT_CODE \$rc; exit \$rc"
