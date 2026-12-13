#!/usr/bin/env bash
set -euo pipefail
t=/opt/relion-opt-tools/testbed
id=${1:?usage: baseline.sh 10028|10097|13510 LABEL}
label=${2:?run label required}; [[ $label =~ ^[A-Za-z0-9._-]+$ && $label != . && $label != .. ]]
case "$id" in
  10028) px=1.34; box=360; start_limit=60; diameter=360; sym=C1;;
  10097) px=1.31; box=256; start_limit=30; diameter=180; sym=C3;;
  13510) px=1.16; box=288; start_limit=20; diameter=270; sym=C1;;
  *) exit 2;;
esac
r=$t/runs/EMPIAR-$id
d=$t/datasets/EMPIAR-$id
out=$r/$label
mkdir "$out"
exec > "$out/refine.log" 2>&1
b=$t/builds/S2-adaptive/bin/relion_refine_mpi
export LD_LIBRARY_PATH="/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}" PYTHONPATH="$t/runs/A1/pydeps"
export CUDA_MPS_PIPE_DIRECTORY="$out/no-mps" TMPDIR="$out/tmp"
unset GPU_LOCK_ALLOW_BUSY RELION_Q5_COARSE_WORKSPACE RELION_Q5_TRANSLATION_REUSE RELION_T1_ACCURACY_REUSE
mkdir "$TMPDIR"
cd "$d"
python3 - "$id" <<'PYCHECK'
import hashlib,json,sys
from pathlib import Path
m=json.loads(Path('subset-manifest.json').read_text());assert m['id']==sys.argv[1] and m['images']==10000
p=Path('subset.mrcs'); assert p.stat().st_size==1024+m['image_bytes']
with p.open('rb') as f:assert hashlib.file_digest(f,'sha256').hexdigest()==m['stack_sha256']
PYCHECK
if [[ $id == 13510 ]]; then
    PYTHONPATH="$PYTHONPATH:$t/tools" python3 - "$out/subset.star" <<'PYNATIVE'
from collections import Counter
from pathlib import Path
from starfile_np import read_star
import hashlib,json,shutil,sys
m=json.loads(Path('subset-manifest.json').read_text()); assert hashlib.sha256(Path('subset.star').read_bytes()).hexdigest()==m['subset_star_sha256']
s=read_star('subset.star');p=s['particles'].first_loop;o=s['optics'].first_loop
assert set(o['rlnImageSize'])=={288} and set(o['rlnImagePixelSize'])=={1.16} and o.nrows==18
assert set(p['rlnImageName'])=={f'{i:06d}@subset.mrcs' for i in range(1,10001)} and p.nrows==10000
assert Counter(str(x) for x in p['rlnRandomSubset'])==m['deposited_halves']; print('Verified native optics and half-sets',m['deposited_halves'])
shutil.copyfile('subset.star',sys.argv[1])
PYNATIVE
else
/opt/relion-opt-tools/relion-fixed/bin/relion_convert_star --i subset_legacy.star --o "$out/subset.star" --box_size "$box"
PYTHONPATH="$PYTHONPATH:$t/tools" python3 - "$id" "$out/subset.star" "$px" "$box" <<'PYSTAR'
import sys
from starfile_np import read_star
from collections import Counter
from pathlib import Path
id,path,px,box=sys.argv[1:];s=read_star(path);o=s.block('optics').first_loop;p=s.block('particles').first_loop
assert set(o['rlnImageSize'])=={int(box)} and all(abs(x-float(px))<.001 for x in o['rlnImagePixelSize'])
assert len(p.rows())==10000 and set(p['rlnImageName'])=={f'{i:06d}@subset.mrcs' for i in range(1,10001)}
print('Optics',o.rows());print('Input particle rows',len(p.rows()))
orig=read_star(Path('subset_legacy.star')).blocks[0].first_loop
for k in ('rlnDefocusU','rlnDefocusV','rlnDefocusAngle'):
    import numpy as np
    assert np.allclose(orig[k],p[k],rtol=0,atol=.00001),k
if id=='10097':
    assert (orig['rlnRandomSubset']==p['rlnRandomSubset']).all();print('Preserved halves',Counter(p['rlnRandomSubset']))
PYSTAR
fi
sha256sum "$out/subset.star" > "$out/converted-star.sha256"
sha256sum -c reference.sha256
/opt/cuda/current/bin/cuobjdump --list-elf "$b" > "$out/cubins.txt"
grep -q sm_89 "$out/cubins.txt"
sha256sum -c "$t/runs/S1S2-repeat.DlkHS6/binary.sha256"
cmd=(mpirun --allow-run-as-root -n 3 "$b" --o "$out/run" --auto_refine --split_random_halves --i "$out/subset.star" --ref reference.mrc --firstiter_cc --ini_high "$start_limit" --dont_combine_weights_via_disc --pool 30 --pad 1 --ctf --particle_diameter "$diameter" --flatten_solvent --zero_mask --oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 --offset_range 5 --offset_step 2 --sym "$sym" --low_resol_join_halves 40 --norm --scale --j 4 --gpu 0 --random_seed 1)
{ printf '%q ' "${cmd[@]}"; printf '\n'; } > "$out/command.sh"
flock /tmp/relion-opt-build-or-bench.lock "$t/gpu_lock.sh" bash -c '
    start=$(date +%s.%N)
    rc=0; "$@" || rc=$?
    python3 -c '\''import sys; print(f"WALL_SECONDS {float(sys.argv[2])-float(sys.argv[1]):.3f}")'\'' "$start" "$(date +%s.%N)"
    exit "$rc"
' _ "${cmd[@]}"
printf 'EXIT_CODE 0\n'
for half in 1 2; do test -s "$out/run_half${half}_class001_unfil.mrc"; done
test -s "$out/run_data.star"

mkdir "$out/pp"
/opt/relion-opt-tools/relion-fixed/bin/relion_postprocess --mask "$d/mask.mrc" --i "$out/run_half1_class001_unfil.mrc" --o "$out/pp/postprocess" --angpix "$px" --auto_bfac --autob_lowres 10 > "$out/postproc.log" 2>&1
python3 "$t/tools/fsc_metrics.py" "$out" | tee "$out/fsc.txt"
PYTHONPATH="$PYTHONPATH:$t/tools" python3 - "$out" <<'PYRESULT'
from pathlib import Path
from collections import Counter
import math,re,sys
from starfile_np import read_star
r=Path(sys.argv[1]);s=(r/'refine.log').read_text(); assert 'CUDA-ACC=single' in s and 'EXIT_CODE 0' in s
angles=[float(x) for x in re.findall(r'OrientationalSampling=\s*([0-9.]+)',s)]; assert angles
p=read_star(r/'run_it000_data.star').block('particles').first_loop; c=Counter(p['rlnRandomSubset']);assert set(c)=={1,2} and sum(c.values())==10000
f=(r/'fsc.txt').read_text();v=[float(x) for x in re.search(r'masked0\.143 (\S+)\s+masked0\.5 (\S+)',f).groups()];assert all(math.isfinite(x) and x>0 for x in v)
(r/'verified.txt').write_text(f'initial halves={dict(c)}\nfinest sampling={min(angles)} deg\n{f}')
PYRESULT
