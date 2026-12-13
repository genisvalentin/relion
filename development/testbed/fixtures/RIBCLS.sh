#!/bin/bash
# FIX-RIB-CLS (I95 candidate fixture): 3D classification WITHOUT alignment of FIX-RIB-MB6K (6,000 particles, 288 px,
# 1.675 A/px, fixture-288-r2 = v3) with the user's LSU body mask (v3, resampled to 288) as solvent mask.
# Poses/offsets/CTF/halves from the fixture particle STAR; reference = fixture reference.mrc (consensus).
# Inputs: RELION_BIN, OUTDIR. Optional NRANKS (3), NTHREADS (8), K (4), ITER (25), EXTRA_FLAGS, GPU_FLAGS (empty = CPU).
set -euo pipefail
F=/opt/relion-opt-tools/testbed/runs/I62/fixture-288-r2
mkdir -p "$OUTDIR"; cd "$F"
t0=$(date +%s.%N)
rc=0
mpirun --allow-run-as-root -n ${NRANKS:-3} ${RANK_WRAPPER:-} "$RELION_BIN/relion_refine_mpi" --o "$OUTDIR/run" \
  --i particles.star --ref reference.mrc --ini_high 20 --K ${K:-4} --tau2_fudge 4 --iter ${ITER:-25} --skip_align \
  --solvent_mask mask_lsu.mrc --ctf --zero_mask --flatten_solvent --particle_diameter 360 --pad 2 --sym C1 \
  --norm --scale --random_seed 9500 --j ${NTHREADS:-8} --pool 30 --dont_combine_weights_via_disc ${GPU_FLAGS:-} ${EXTRA_FLAGS:-} || rc=$?
echo "WALL_SECONDS $(python3 -c "print(round($(date +%s.%N) - $t0, 1))")"
echo "EXIT_CODE $rc"
