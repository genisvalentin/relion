#!/usr/bin/env bash
# I86-S2 shared-memory defect: the wavg table variant needs 4*T XFLOATs of dynamic shared memory (> 48 KB for T > 3072).
# One iteration on sub200 at 40 A (broad posteriors, tiny images) with --offset_range 16 --offset_step 1 (~3,220 fine
# translations, inside ACC_TILED_MAX_TRANSLATIONS = 4000). Arms: INT17 as shipped (tables built -> launch over the limit),
# I86f (guard a9e71d1c), INT17 with RELION_I86_TAB=0 (stock kernels, reference). Maps compared, then deleted.
# usage: tabguard.sh OUTDIR (from anywhere; bench lock + gpu_lock.sh per arm)
set -u
T=/opt/relion-opt-tools/testbed
D=$T/${1:?outdir}
PROJ=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
FIX=$T/fixtures
REF=$PROJ/Refine3D/job019/run_class001.mrc
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p "$D"
for b in INT17 I86f; do ( cd $T/builds/$b && sha256sum -c --quiet executables.sha256 && echo "$b $(cat source.sha)" ) >> "$D/receipt.txt" || exit 2; done
run() {   # arm, build, env...
  local arm=$1 B=$T/builds/$2; shift 2
  local O=$D/$arm; mkdir -p "$O"
  echo "== $arm $(date +%H:%M:%S) $*"
  ( cd "$PROJ" && flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env "$@" "$B/bin/relion_refine" \
      --i $FIX/sub200.star --ref $REF --o $O/run --K 1 --iter 1 --tau2_fudge 1 \
      --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
      --oversampling 1 --offset_range 16 --offset_step 1 --sym C1 --healpix_order 2 --ini_high 40 \
      --gpu 0 --j 2 --pool 10 --preread_images --dont_combine_weights_via_disc --random_seed 1 --pad 1 ) > "$O/run.log" 2>&1
  echo "rc_$arm=$?"
  grep -aE "I86_TAB|illegal|ERROR|rror|invalid" "$O/run.log" | head -6 | cut -c1-200
  grep -aE "Number of translations|translations" "$O/run.log" | head -2 | cut -c1-160
}
run int17 INT17 RELION_I86_ARM=int17
run guard I86f RELION_I86_ARM=guard
run stock INT17 RELION_I86_TAB=0
python3 - "$D" <<'EOF'
import sys
from pathlib import Path
import numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/tools')
from mrc_np import read_mrc
d = Path(sys.argv[1]); m = 'run_it001_class001.mrc'
def rr(a, b):
    x = read_mrc(str(a))[0].astype(np.float64); y = read_mrc(str(b))[0].astype(np.float64)
    return float(np.sqrt(((x - y) ** 2).sum() / (x * x).sum()))
for a in ('guard', 'int17'):
    if (d / a / m).exists() and (d / 'stock' / m).exists():
        print(f'map rel_rms {a} vs stock: {rr(d / a / m, d / "stock" / m):.3e}')
    else:
        print(f'{a}: no map')
EOF
find "$D" -type f \( -name '*.mrc' -o -name '*.mrcs' -o -name '*.bild' \) -delete
echo I86_TABGUARD_DONE
