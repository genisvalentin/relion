#!/bin/bash
# L4: local search around job019 poses, HEALPix order 4, sigma_ang 2.5, reference 7 A
source "$(dirname "$0")/common.sh"; run_refine --healpix_order 4 --sigma_ang 2.5 --ini_high 7
