#!/bin/bash
# G2: early global search, HEALPix order 2, reference low-passed to 25 A
source "$(dirname "$0")/common.sh"; run_refine --healpix_order 2 --ini_high 25
