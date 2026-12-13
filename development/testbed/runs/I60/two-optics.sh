#!/usr/bin/env bash
# Two fields of view in one miniature refinement: verify per-optics windows.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/I60
B=$T/builds/I60FourierBoxLog
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
D=$(realpath -m "${1:?fresh results directory}")
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
mkdir "$D"
(cd "$B"; sha256sum -c executables.sha256) | tee "$D/build-hashes.txt"
for var in ${!RELION_@}; do unset "$var"; done
unset GPU_LOCK_ALLOW_BUSY CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
cd "$P"
python3 - "$T/fixtures/sub200.star" "$D/two-optics.star" <<'PY'
# Small experiment-only optics fixture, not an imaging accuracy benchmark.
from pathlib import Path
import sys
header, marker, particle = Path(sys.argv[1]).read_text().partition('data_particles\n')
assert marker
lines=header.splitlines()
i, = [i for i,line in enumerate(lines) if line.startswith('opticsGroup1')]
a=lines[i].split()
assert a[1]=='1' and a[8]=='256'
b=a.copy(); b[0]='opticsGroup2'; b[1]='2'; b[7]=f'{1.25*float(a[7]):.9f}'
lines.insert(i+1,' '.join(b))
labels=[line for line in particle.splitlines() if line.startswith('_')]
idx, = [i for i,line in enumerate(labels) if line.startswith('_rlnOpticsGroup ')]
rows=[line.split() for line in particle.splitlines() if '@' in line][:20]
assert len(rows)==20 and all(len(r)==len(labels) and r[idx]=='1' for r in rows)
for r in rows[10:]: r[idx]='2'
Path(sys.argv[2]).write_text('\n'.join(lines)+'\n'+marker+'\nloop_\n'+'\n'.join(labels)+'\n'+'\n'.join(' '.join(r) for r in rows)+'\n')
PY
sha256sum "$D/two-optics.star" > "$D/inputs.sha256"
"$T/gpu_lock.sh" "$B/bin/relion_refine" --i "$D/two-optics.star" --ref Refine3D/job019/run_class001.mrc \
    --o "$D/run" --K 1 --iter 1 --tau2_fudge 1 --ctf --norm --scale --particle_diameter 200 --zero_mask \
    --flatten_solvent --healpix_order 1 --ini_high 12 --oversampling 1 --coarse_size 24 \
    --offset_range 1 --offset_step 2 --sym D2 --j 4 --gpu 0 --pad 1 --random_seed 1 > "$D/run.log" 2>&1
test -s "$D/run_it001_data.star"
# The order-1 angular limit gives coarse 16/20; current N=74 is remapped
# to the two optics groups' fields of view and rounded up to even.
python3 "$S/tests/check_fourier_box_log.py" "$D/run.log" 1:1:16:76 1:2:20:94
bash "$T/tools/clean_run.sh" "$D" > "$D/cleanup.log"
