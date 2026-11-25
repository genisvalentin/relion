#!/bin/bash
# G3 regime with a multi-reference STAR as --ref (A2_REF_STAR): every class is active in iteration 1's coarse pass.
source /opt/relion-opt-tools/testbed/fixtures/regimes/common.sh
COMMON=${COMMON/--ref $REF/--ref $A2_REF_STAR}
run_refine --healpix_order 3 --ini_high 12
