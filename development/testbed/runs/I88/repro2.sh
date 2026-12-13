#!/usr/bin/env bash
# I88 real-workload reproduction (r2): one global-search iteration (G3 regime: HEALPix order 3, reference at 12 A) on
# sub200 with a wide translational search (--offset_range 14 --offset_step 1: 613 coarse / 2452 fine translations, within
# ACC_TILED_MAX_TRANSLATIONS = 4000, so BP8 is dispatched). Build given as $1 (V11-Ada = 5897ed9d, or the I88 build).
# Arms: BP8 x2 (default), BB7 x2 (RELION_BP8=0, the dispatch-guard path), and BP8 with RELION_BP8_DUMP (25 calls) to
# count significant translations per orientation. Maps compared (rel. RMS), then maps and dumps deleted.
# usage: repro2.sh BUILD OUTDIR   (launch from anywhere; takes the bench lock and gpu_lock.sh per arm)
set -u
T=/opt/relion-opt-tools/testbed
B=$T/builds/${1:?build}; D=$T/${2:?outdir}
PROJ=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
FIX=$T/fixtures
REF=$PROJ/Refine3D/job019/run_class001.mrc
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p "$D"
( cd "$B" && sha256sum -c --quiet executables.sha256 && cat executables.sha256 ) > "$D/receipt.txt" || exit 2
run() {   # arm, env...
  local arm=$1; shift
  local O=$D/$arm; mkdir -p "$O"
  echo "== $arm $(date +%H:%M:%S) $*"
  ( cd "$PROJ" && flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env "$@" "$B/bin/relion_refine" \
      --i $FIX/sub200.star --ref $REF --o $O/run --K 1 --iter 1 --tau2_fudge 1 \
      --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
      --oversampling 1 --offset_range 14 --offset_step 1 --sym C1 --healpix_order 3 --ini_high 12 \
      --gpu 0 --j 4 --pool 10 --preread_images --dont_combine_weights_via_disc --random_seed 1 --pad 1 ) > "$O/run.log" 2>&1
  echo "rc_$arm=$?"
  grep -aE "illegal|ERROR|rror" "$O/run.log" | head -5
}
run bp8.1 RELION_I88_ARM=bp8
run bb7.1 RELION_BP8=0
run bp8.2 RELION_I88_ARM=bp8
run bb7.2 RELION_BP8=0
mkdir -p $D/bp8cap.1/dump
run bp8cap.1 RELION_BP8_DUMP=$D/bp8cap.1/dump/bp.dump RELION_BP8_DUMP_AT=0 RELION_BP8_DUMP_N=25 RELION_BP8_DUMP_STEP=8
python3 - "$D" <<'EOF'
import struct, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/tools')
from mrc_np import read_mrc
d = Path(sys.argv[1])
def rr(a, b):
    x = read_mrc(str(a))[0].astype(np.float64); y = read_mrc(str(b))[0].astype(np.float64)
    return float(np.sqrt(((x - y) ** 2).sum() / (x * x).sum()))
m = 'run_it001_class001.mrc'
for a, b in (('bp8.1', 'bp8.2'), ('bb7.1', 'bb7.2'), ('bb7.1', 'bp8.1'), ('bb7.1', 'bp8.2'), ('bb7.2', 'bp8.1')):
    if (d / a / m).exists() and (d / b / m).exists():
        print(f'map rel_rms {a} vs {b}: {rr(d / a / m, d / b / m):.3e}')
mx_all, over = 0, 0
for p in sorted((d / 'bp8cap.1/dump').glob('bp.dump*')):
    with open(p, 'rb') as f:
        h = struct.unpack('<12q', f.read(96)); sc = struct.unpack('<3f', f.read(12))
        npx, T, O = h[0] * h[1], h[2], h[3]
        f.seek(108 + 4 * (4 * npx + 2 * T))
        w = np.frombuffer(f.read(4 * O * T), '<f4').reshape(O, T)
    per = (w >= sc[0]).sum(1)
    mx_all = max(mx_all, int(per.max())); over += int((per > 512).sum())
    print(f'{p.name}: T {T} O {O} significant pairs {int(per.sum())} max per orientation {int(per.max())} orientations > 512: {int((per > 512).sum())}')
print(f'MAX significant translations per orientation {mx_all}; orientations above 512: {over}')
EOF
find "$D" -type f \( -name '*.mrc' -o -name '*.mrcs' -o -name 'bp.dump*' -o -name '*.bild' \) -delete
echo I88_REPRO2_DONE
