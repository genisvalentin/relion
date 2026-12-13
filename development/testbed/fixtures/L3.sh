#!/bin/bash
# ENV-5: L3 milestone benchmark = tutorial Refine3D/job019 flags (beta-gal, 4501 particles, D2), 1 GPU, 2 followers.
# Inputs: RELION_BIN, OUTDIR. Optional NTHREADS (default 4), EXTRA_FLAGS, INI_HIGH (default 50; D0 fork), LOCAL_ORDER.
set -euo pipefail
PROJ=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
mkdir -p "$OUTDIR"; cd "$PROJ"
t0=$(date +%s.%N)
rc=0
mpirun --allow-run-as-root -n ${NRANKS:-3} ${RANK_WRAPPER:-} "$RELION_BIN/relion_refine_mpi" --o "$OUTDIR/run" --auto_refine --split_random_halves \
  --i Extract/job018/particles.star --ref Class3D/job016/run_it025_class001_box256.mrc --firstiter_cc --ini_high ${INI_HIGH:-50} \
  --dont_combine_weights_via_disc ${PREREAD---preread_images} --pool ${POOL:-30} --pad 1 --ctf --particle_diameter 200 --flatten_solvent --zero_mask \
  --oversampling 1 --healpix_order 2 --auto_local_healpix_order ${LOCAL_ORDER:-4} --offset_range 5 --offset_step 2 --sym D2 \
  --low_resol_join_halves 40 --norm --scale --j ${NTHREADS:-4} --gpu 0 --random_seed 1 ${EXTRA_FLAGS:-} || rc=$?
echo "WALL_SECONDS $(python3 -c "print(round($(date +%s.%N) - $t0, 1))")"
echo "EXIT_CODE $rc"
