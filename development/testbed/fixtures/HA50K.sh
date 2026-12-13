#!/bin/bash
# FIX-HA-50K: EMPIAR-10097 HA trimer, frozen 50,000-particle subset (deposited half-sets), saved command of
# runs/EMPIAR-10097/baseline-50k-r1/command.sh with the binary/output/threads parameterised. 1 GPU, 2 followers.
# Inputs: RELION_BIN, OUTDIR. Optional NTHREADS (default 4), EXTRA_FLAGS, RANK_WRAPPER.
set -euo pipefail
DS=/opt/relion-opt-tools/testbed/datasets/EMPIAR-10097/50k
STAR=/opt/relion-opt-tools/testbed/runs/EMPIAR-10097/baseline-50k-r1/subset.star   # sha256 a3d1df82... (converted-star.sha256)
mkdir -p "$OUTDIR"; cd "$DS"
t0=$(date +%s.%N)
rc=0
mpirun --allow-run-as-root -n ${NRANKS:-3} ${RANK_WRAPPER:-} "$RELION_BIN/relion_refine_mpi" --o "$OUTDIR/run" --auto_refine --split_random_halves \
  --i "$STAR" --ref reference.mrc --firstiter_cc --ini_high 30 --dont_combine_weights_via_disc --pool 30 --pad 1 --ctf \
  --particle_diameter 180 --flatten_solvent --zero_mask --oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 \
  --offset_range 5 --offset_step 2 --sym C3 --low_resol_join_halves 40 --norm --scale --j ${NTHREADS:-4} --gpu 0 --random_seed 1 ${EXTRA_FLAGS:-} || rc=$?
echo "WALL_SECONDS $(python3 -c "print(round($(date +%s.%N) - $t0, 1))")"
echo "EXIT_CODE $rc"
