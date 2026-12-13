#!/bin/bash
# FIX-RIB-30K full auto-refine (EMPIAR-10028 frozen 30k ribosome, box 360, 1.34 A/px, C1), the recipe of
# runs/Q6-ctf-transfer/plan.json (n3/j4, pad 1, 60 A start, no MPS). Inputs: RELION_BIN, OUTDIR. Optional NTHREADS, EXTRA_FLAGS.
set -euo pipefail
DS=/opt/relion-opt-tools/testbed/datasets/EMPIAR-10028/30k
STAR=/opt/relion-opt-tools/testbed/runs/EMPIAR-10028/baseline-30k-r1/subset.star
mkdir -p "$OUTDIR"; cd "$DS"
t0=$(date +%s.%N)
rc=0
mpirun --allow-run-as-root -n ${NRANKS:-3} ${RANK_WRAPPER:-} "$RELION_BIN/relion_refine_mpi" --o "$OUTDIR/run" --auto_refine --split_random_halves \
  --i "$STAR" --ref reference.mrc --firstiter_cc --ini_high ${INI_HIGH:-60} --dont_combine_weights_via_disc --pool 30 --pad 1 --ctf \
  --particle_diameter 360 --flatten_solvent --zero_mask --oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 \
  --offset_range 5 --offset_step 2 --sym C1 --low_resol_join_halves 40 --norm --scale --j ${NTHREADS:-4} --gpu 0 --random_seed 1 ${EXTRA_FLAGS:-} || rc=$?
echo "WALL_SECONDS $(python3 -c "print(round($(date +%s.%N) - $t0, 1))")"
echo "EXIT_CODE $rc"
