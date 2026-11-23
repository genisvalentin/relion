#!/usr/bin/env bash
# Production regression on real beta-gal particle images; run under gpu_lock.sh.
# Usage: i25_multiclass.sh TESTBED BINARY OUTDIR [SANITIZER [CHECKPOINT]]
# Without CHECKPOINT, produce the seeded iteration-1 model using the original
# kernel (RELION_D2C_IMPL=0). With CHECKPOINT, integrate both positive classes
# from that model; run with RELION_D2C_CHECK=1 to count actual tiled consumers.
# Repeat memcheck for RELION_D2C_IMPL=1/2 and RELION_Q5_COARSE_WORKSPACE=0/1.
# To exercise the cap with workspace on, omit CHECKPOINT and set I25_REF to
# the absolute seeded run_it001_model.star and I25_INI_HIGH=4.5.
set -euo pipefail
[[ $# -ge 3 && $# -le 5 ]] || { echo 'Expected TESTBED BINARY OUTDIR [SANITIZER [CHECKPOINT]]' >&2; exit 2; }
if [[ $# == 5 ]]; then checkpoint=$(realpath "$5"); fi
tb=$(realpath "$1")
bin=$(realpath "$2")
out=$(realpath -m "$3")
mkdir -p "$out"
proj=${RELION_BETAGAL_PROJECT:-/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults}
cd "$proj"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export RELION_D2C_VERBOSE=1
run() {
    if [[ -z $sanitizer ]]; then exec "$bin" "$@"; fi
    : "${RELION_D2C_IMPL:?Set tiled mode 1 (direct) or 2 (expanded)}"
    [[ $RELION_D2C_IMPL == 1 || $RELION_D2C_IMPL == 2 ]] || return 2
    export RELION_D2C_CHECK=1
    "$sanitizer" --tool memcheck --error-exitcode 42 --kernel-name 'kns=d2c_tiled' --print-limit 4 \
        "$bin" "$@" 2>&1 | tee "$out/memcheck.log"
    # A clean single-class or non-tiled run is not an alignment regression test.
    python3 - "$out/memcheck.log" "$RELION_D2C_IMPL" "$1" <<'CHECK'
from pathlib import Path
import re, sys
log = Path(sys.argv[1]).read_text()
geometries = [(int(t), int(p)) for t, p in re.findall(r'D2C O=\d+ T=(\d+) P=(\d+)', log)]
# The continuation fits the slab; the seeded high-resolution run must exceed it.
def expected_geometry(t, p):
    stride_floats = (2*t*p + 2*p + t + 8 + 1) // 2 * 2
    fits = 2 * stride_floats * 4 <= 4 * 1024**2
    return t % 2 == 1 and fits == (sys.argv[3] == '--continue')

if not (geometries and all(expected_geometry(t, p) for t, p in geometries)
        and re.search(r'^D2C_CHECK impl=' + sys.argv[2] + r' calls=16 values=[1-9]\d* ', log, re.M)
        and re.search(r'^========= ERROR SUMMARY: 0 errors$', log, re.M)):
    sys.exit('Expected two tiled class launches per particle, odd T, expected slab geometry and clean memcheck')
CHECK
}
sanitizer=${4:-}
if [[ $# == 5 ]]; then
    run --continue "$checkpoint" --o "$out/run" --iter 2 --gpu 0 --j 1
    exit
fi
python3 - "$tb/fixtures/sub200.star" "$out/particles.star" <<'STAR'
from pathlib import Path
import sys
rows = Path(sys.argv[1]).read_text().splitlines(keepends=True)
first = next(i for i, line in enumerate(rows) if '@Extract/' in line)
if len(rows[first:first+8]) != 8 or not all('@Extract/' in line for line in rows[first:first+8]):
    sys.exit('Expected eight real particle rows')
Path(sys.argv[2]).write_text(''.join(rows[:first+8]))
STAR
run --i "$out/particles.star" \
    --ref "${I25_REF:-Refine3D/job019/run_class001.mrc}" \
    --o "$out/run" --K 2 --iter 1 --tau2_fudge 1 --ctf --norm --scale \
    --particle_diameter 200 --zero_mask --oversampling 1 --offset_range 5 --offset_step 2 \
    --sym C1 --gpu 0 --j 1 --pool 1 --preread_images --random_seed 1 --pad 1 \
    --healpix_order 5 --sigma_ang 1.2 --ini_high "${I25_INI_HIGH:-12}"
