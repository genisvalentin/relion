#!/bin/bash
# I56: G3 without --zero_mask (noise-image masking: makeNoiseImage kernels + transformer1 backward on the prep stream)
source /opt/relion-opt-tools/testbed/fixtures/regimes/common.sh
COMMON=${COMMON/--zero_mask /}
run_refine --healpix_order 3 --ini_high 12
