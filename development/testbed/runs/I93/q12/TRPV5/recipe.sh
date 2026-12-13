#!/bin/bash
# FIX-TRPV5-50K: EMPIAR-10256 TRPV5 + 1 calmodulin (pseudo-C4 channel, C4 axis = z; CaM breaks it), C1,
# 49,988 curated particles (first 50k, 1 corrupt image excluded) (richest-first micrograph order) with deposited poses/halves, box 256, 1.059 A/px.
# Broad/multi-modal posterior fixture (near-degenerate C4-related poses). 1 GPU, 2 followers.
# Recipe includes --solvent_mask/--solvent_correct_fsc (without: in-run res stalls ~8 A, image size 132).
# Inputs: RELION_BIN, OUTDIR. Optional NTHREADS (default 4), PAD (default 1), EXTRA_FLAGS, RANK_WRAPPER.
set -euo pipefail
DS=/opt/relion-opt-tools/testbed/datasets/EMPIAR-10256
mkdir -p "$OUTDIR"; cd "$DS"
t0=$(date +%s.%N)
rc=0
mpirun --allow-run-as-root -n ${NRANKS:-3} ${RANK_WRAPPER:-} "$RELION_BIN/relion_refine_mpi" --o "$OUTDIR/run" --auto_refine --split_random_halves \
  --i subset50k.star --ref reference.mrc --firstiter_cc --ini_high 30 --dont_combine_weights_via_disc --pool 30 --pad ${PAD:-1} --ctf \
  --particle_diameter 180 --flatten_solvent --zero_mask --oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 \
  --offset_range 5 --offset_step 2 --sym C1 --low_resol_join_halves 40 --norm --scale --j ${NTHREADS:-4} --gpu 0 --random_seed 1 \
  --solvent_mask "$DS/mask.mrc" --solvent_correct_fsc ${EXTRA_FLAGS:-} || rc=$?
echo "WALL_SECONDS $(python3 -c "print(round($(date +%s.%N) - $t0, 1))")"
echo "EXIT_CODE $rc"
