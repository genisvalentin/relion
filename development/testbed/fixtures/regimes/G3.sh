#!/bin/bash
# G3: global search, HEALPix order 3 (heaviest global coarse pass), reference low-passed to 12 A
source "$(dirname "$0")/common.sh"; run_refine --healpix_order 3 --ini_high 12
