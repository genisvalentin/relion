#!/usr/bin/env bash
# I61 fix verification: ASan run of the reproducer on the fixed tree (must be clean), and on Release builds the
# reproducer (--oversampling 0, must exit 0) plus a normal adaptive run (--oversampling 1) on the fixed build and on
# opt/int19 (outputs compared with posecmp-style row diff; the fix only enlarges an allocation).
set -uo pipefail
T=/opt/relion-opt-tools/testbed
cd $T
rm -rf builds/I61asanfix
ASAN_SRC=$T/src/wt/I61 ASAN_BUILD=$T/builds/I61asanfix bash runs/I61/asan.sh runs/I61/asan-fix-r1; echo rc_asan=$?
[[ -x builds/I61/bin/relion_refine ]] || { rm -rf builds/I61; bash runs/I61/build.sh $(git -C src/wt/I61 rev-parse HEAD) || { echo I61_BUILD_FAIL; exit 1; }; }
D=$(realpath -m runs/I61/verify-r1)
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
mkdir "$D"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
for v in ${!RELION_@}; do unset "$v"; done
cd "$P"
run() {  # NAME BUILD OVERSAMPLING
  local rc=0
  "$T/gpu_lock.sh" "$T/builds/$2/bin/relion_refine" --i "$T/fixtures/sub200.star" --ref Refine3D/job019/run_class001.mrc \
    --K 1 --iter 1 --tau2_fudge 1 --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
    --healpix_order 1 --ini_high 12 --offset_range 1 --offset_step 2 --sym D2 --j 4 --pool 10 --random_seed 1 --pad 1 \
    --o "$D/$1/run" --gpu 0 --oversampling $3 > "$D/$1.log" 2>&1 || rc=$?
  echo "I61_VERIFY $1 build $2 oversampling $3 exit $rc $(grep -m1 -E 'glibc|malloc|corrupt|ERROR' "$D/$1.log" | cut -c1-100)"
}
for x in fix-os0 int19-os1 fix-os1 int19-os1b; do mkdir "$D/$x"; done
run fix-os0 I61 0
run int19-os1 INT19 1
run fix-os1 I61 1
run int19-os1b INT19 1
python3 - "$D" <<'EOF'
import sys
from pathlib import Path
sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I64')
from posecmp import blocks, wrap
D = Path(sys.argv[1])
def poses(d):
    b = blocks(d / 'run_it001_data.star')['data_particles']
    c, r = b; i = {x: c.index(x) for x in c}
    return [tuple(float(x[i[k]]) for k in ('_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi', '_rlnOriginXAngst', '_rlnOriginYAngst')) for x in r]
ref = poses(D / 'int19-os1')
for o in ('fix-os1', 'int19-os1b'):
    p = poses(D / o)
    n = sum(1 for a, b in zip(ref, p) if max(abs(wrap(a[k] - b[k])) for k in range(3)) > 0.01 or max(abs(a[k] - b[k]) for k in (3, 4)) > 0.01)
    print('I61_POSES int19-os1 vs', o, 'changed', n, 'of', len(ref))
EOF
rm -f "$D"/*/run_*.mrc
du -sh "$D"
echo I61_VERIFY_DONE
