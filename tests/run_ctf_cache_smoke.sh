#!/usr/bin/env bash
# Internal smoke fixture: executable, output directory, then RELION flags.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
EXE=$1 OUT=$2; shift 2
mkdir -p "$OUT"
export RELION_CTF_CACHE=1
unset RELION_CTF_CACHE_DIAGNOSTICS_DIR RELION_CTF_BYTE_PARITY_DIR RELION_CTF_TRACE_DIR
cd "$P"
mpirun --allow-run-as-root -n 3 "$EXE" --i "$T/fixtures/sub200.star" \
    --ref Refine3D/job019/run_class001.mrc --o "$OUT/run" --K 1 --iter 1 \
    --tau2_fudge 1 --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
    --oversampling 1 --offset_range 5 --offset_step 2 --sym C1 --healpix_order 3 --ini_high 12 \
    --gpu 0 --j 4 --pool 10 --preread_images --dont_combine_weights_via_disc --random_seed 1 --pad 1 \
    "$@" > "$OUT/refine.log" 2>&1
grep -Fq 'Thread 0 on follower 1 mapped to device 0' "$OUT/refine.log"
grep -Fq 'Thread 0 on follower 2 mapped to device 0' "$OUT/refine.log"
test -s "$OUT/run_it001_data.star"
test -s "$OUT/run_it001_class001.mrc"
