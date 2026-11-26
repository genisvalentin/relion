#!/bin/bash
# D4 mover M2 check: NOPRIOR global search at HEALPix order 3 (pass-A comparator for L4loc.sh + RELION_D4_MOVER2_TEST_ORDER=3)
source /opt/relion-opt-tools/testbed/fixtures/regimes/common.sh; run_refine --healpix_order 3 --ini_high 7
