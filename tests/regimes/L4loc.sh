#!/bin/bash
# D4 mover check: L4 local search (= fixtures/regimes/L4.sh: HEALPix order 4, sigma_ang 2.5, reference 7 A)
source /opt/relion-opt-tools/testbed/fixtures/regimes/common.sh; run_refine --healpix_order 4 --sigma_ang 2.5 --ini_high 7
