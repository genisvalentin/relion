#!/bin/bash
# Stage-A validation parity (review item 9): G3 iteration 1 with --firstiter_cc, then --continue into iteration 2 with
# --oversampling 0. Production rejects maxCC without oversampling (ERROR-SHWS23sep2022) in iteration 2; a staged block
# must reject it identically. Reports CONT_EXIT_CODE (the continue step) in the log.
source /opt/relion-opt-tools/testbed/fixtures/regimes/common.sh
run_refine --healpix_order 3 --ini_high 12 --firstiter_cc
rc=0
"$RELION_BIN/${RELION_EXE:-relion_refine}" --continue $OUTDIR/run_it001_optimiser.star --o $OUTDIR/cont --iter 2 --oversampling 0 \
  --gpu 0 --j $NTHREADS --pool 10 --preread_images --dont_combine_weights_via_disc || rc=$?
echo "CONT_EXIT_CODE $rc"
