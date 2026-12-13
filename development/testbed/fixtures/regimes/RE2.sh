# Ribosome early-iteration replay (state of auto-refine iteration 2): reference = iteration-1 half-1 map of the native
# head run (fixtures/rib_it001_half1_v2.mrc), 60 A, healpix 2, oversampling 1. Broad posteriors; diagnostic only.
source "$(dirname "$0")/common_rib.sh"; COMMON="${COMMON/--ref $REF/--ref $FIX/rib_it001_half1_v2.mrc}"; run_refine --healpix_order 2 --ini_high ${RE2_HIGH:-60}
