#!/bin/bash
# L5: late local search, HEALPix order 5, sigma_ang 1.2, reference 4.5 A (large current box)
source "$(dirname "$0")/common.sh"; run_refine --healpix_order 5 --sigma_ang 1.2 --ini_high 4.5
