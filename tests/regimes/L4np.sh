#!/bin/bash
# D4 mover check: the same as L4loc.sh without --sigma_ang, i.e. a NOPRIOR global search on the same order-4 grid
source /opt/relion-opt-tools/testbed/fixtures/regimes/common.sh; run_refine --healpix_order 4 --ini_high 7
