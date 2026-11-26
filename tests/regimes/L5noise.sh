#!/bin/bash
# I56: L5 without --zero_mask (noise-image masking on the prep stream, per-particle path)
source /opt/relion-opt-tools/testbed/fixtures/regimes/common.sh
COMMON=${COMMON/--zero_mask /}
run_refine --healpix_order 5 --sigma_ang 1.2 --ini_high 4.5
