#!/bin/bash
# FIX-PFCRT-17K: EMPIAR-10330 PfCRT 7G8 + Fab in nanodisc (~100 kDa protein + disc), C1, all 16,905 deposited final
# particles (deposited half-sets), box 300, 1.035 A/px. Low-SNR / broad-posterior fixture. 1 GPU, 2 followers.
# Inputs: RELION_BIN, OUTDIR. Optional NTHREADS (default 4), PAD (default 1), EXTRA_FLAGS, RANK_WRAPPER.
set -euo pipefail
DS=/opt/relion-opt-tools/testbed/datasets/EMPIAR-10330
mkdir -p "$OUTDIR"; cd "$DS"
t0=$(date +%s.%N)
rc=0
mpirun --allow-run-as-root -n ${NRANKS:-3} ${RANK_WRAPPER:-} "$RELION_BIN/relion_refine_mpi" --o "$OUTDIR/run" --auto_refine --split_random_halves \
  --i subset.star --ref reference.mrc --firstiter_cc --ini_high 30 --dont_combine_weights_via_disc --pool 30 --pad ${PAD:-1} --ctf \
  --particle_diameter 160 --flatten_solvent --zero_mask --oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 \
  --offset_range 5 --offset_step 2 --sym C1 --low_resol_join_halves 40 --norm --scale --j ${NTHREADS:-4} --gpu 0 --random_seed 1 ${EXTRA_FLAGS:-} || rc=$?
echo "WALL_SECONDS $(python3 -c "print(round($(date +%s.%N) - $t0, 1))")"
echo "EXIT_CODE $rc"
