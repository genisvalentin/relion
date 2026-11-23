#!/usr/bin/env bash
# Production regression on real beta-gal particle images; run under gpu_lock.sh.
# Usage: i25_multiclass.sh TESTBED BINARY OUTDIR [SANITIZER [CHECKPOINT]]
set -euo pipefail
tb=$(realpath "$1")
bin=$(realpath "$2")
out=$(realpath -m "$3")
mkdir -p "$out"
proj=${RELION_BETAGAL_PROJECT:-/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults}
python3 - "$tb/fixtures/sub200.star" "$out/particles.star" <<'STAR'
from pathlib import Path
import sys
rows = Path(sys.argv[1]).read_text().splitlines(keepends=True)
first = next(i for i, line in enumerate(rows) if '@Extract/' in line)
assert all('@Extract/' in line for line in rows[first:first+8])
Path(sys.argv[2]).write_text(''.join(rows[:first+8]))
STAR
cd "$proj"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export RELION_D2C_VERBOSE=1
runner=()
if [[ $# -ge 4 && -n $4 ]]; then
    runner=("$4" --tool memcheck --error-exitcode 42 --kernel-name 'kns=d2c_tiled' --print-limit 4)
fi
if [[ $# == 5 ]]; then
    exec "${runner[@]}" "$bin" --continue "$5" --o "$out/run" --iter 2 --gpu 0 --j 1
fi
"${runner[@]}" "$bin" --i "$out/particles.star" --ref Refine3D/job019/run_class001.mrc \
    --o "$out/run" --K 2 --iter 1 --tau2_fudge 1 --ctf --norm --scale \
    --particle_diameter 200 --zero_mask --oversampling 1 --offset_range 5 --offset_step 2 \
    --sym C1 --gpu 0 --j 1 --pool 1 --preread_images --random_seed 1 --pad 1 \
    --healpix_order 5 --sigma_ang 1.2 --ini_high 12
