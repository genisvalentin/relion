#!/usr/bin/env bash
# Diagnose the one D2 iteration-2 pose outside the initial same-seed repeat.
set -euo pipefail
H=$(dirname "$(realpath "$0")")
T=$(realpath "$H/../../..")
B=$T/builds/H5Order7
S=$(realpath "${1:?original mpi results}")
D=$(realpath -m "${2:?fresh diagnostics directory}")
sha=${3:?pinned source commit}
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
[[ $(<"$B/source.sha") == "$sha" ]]
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
cd "$P"
sha256sum -c "$S/input.sha256"
mkdir "$D"
(cd "$B"; sha256sum -c executables.sha256) | tee "$D/build.txt"
for j in 2 3 4 5; do
    r=$D/repeat$j
    mkdir "$r"
    printf 'RELION_H5_ORDER7=0\n' > "$r/env.txt"
    "$T/gpu_lock.sh" env RELION_H5_ORDER7=0 mpirun --allow-run-as-root -n 3 "$B/bin/relion_refine_mpi" \
      --i "$T/fixtures/sub1000.star" --ref Refine3D/job019/run_class001.mrc --o "$r/run" \
      --auto_refine --split_random_halves --auto_iter_max 2 --healpix_order 7 --auto_local_healpix_order 7 \
      --sigma_ang 0.46875 --ini_high 10 --low_resol_join_halves 0 --sym D2 \
      --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent --oversampling 1 \
      --offset_range 2 --offset_step 2 --gpu 0 --j 4 --pool 10 --preread_images --dont_combine_weights_via_disc \
      --random_seed 1 --pad 1 > "$r/run.log" 2>&1
    for i in 001 002; do grep -Eq '^_rlnHealpixOrder +7 *$' "$r/run_it${i}_sampling.star"; done
    echo "H5_ORDER7_OFF_REPEAT_PASS $j"
done
python3 - "$H" "$S" "$D" <<'PY' | tee "$D/pose.log"
import importlib.util
import json
from pathlib import Path
import sys
h, s, d = map(Path, sys.argv[1:])
spec = importlib.util.spec_from_file_location('score',h.parent/'score-tree.py')
score = importlib.util.module_from_spec(spec)
spec.loader.exec_module(score)
results = []
for it in ('001','002'):
    n = 'run_it'+it
    off = s/'D2/off'/n
    candidate = s/'D2/on'/n
    repeat = [s/'D2/repeat'/n, *(d/f'repeat{i}'/n for i in range(2,6))]
    def poses(p):
        _,rows = score.metadata(p.with_name(p.name+'_data.star'))
        return {k:x[1:6] for k,x in rows.items()}
    native, cand = poses(off), poses(candidate)
    shifted = sorted(k for k in native if native[k]!=cand[k])
    variants = [poses(r) for r in repeat]
    c = score.compare(off,candidate)
    controls = [score.compare(off,r) for r in repeat]
    m = 'rlnNrOfSignificantSamples'
    gate = c['pose_diffs']<=max(x['pose_diffs'] for x in controls) and c['different_values'][m]<=max(x['different_values'][m] for x in controls)
    detail = {k:dict(off=native[k], on=cand[k], repeats=[r[k] for r in variants]) for k in shifted}
    results.append(dict(iteration=int(it),on=c,control=controls,shifted_particles=detail,gate=bool(gate)))
(d/'pose.json').write_text(json.dumps(results,indent=2)+'\n')
for r in results:
    print('GATE',r['iteration'],r['gate'],'poses',r['on']['pose_diffs'],[x['pose_diffs'] for x in r['control']], r['shifted_particles'])
raise SystemExit(not all(x['gate'] for x in results))
PY
# Preserve iteration-2 repeat half-maps, remove earlier volumes after scoring.
python3 - "$S" "$D" <<'PY'
from pathlib import Path
import sys
for p in map(Path,sys.argv[1:]):
    removed=[]
    for leaf in sorted([p/s/a for s in ('C1','D2') for a in ('off','repeat','on','check')] if p.name=='mpi-r1' else p.glob('repeat[2-5]')):
        for x in sorted([*leaf.glob('run_it001*.mrc'),*(leaf/'pp').glob('*.mrc')]):
            if x.is_file() and not x.is_symlink():
                removed.append((str(x.relative_to(p)),x.stat().st_size))
                x.unlink()
    (p/'deleted.tsv').write_text(''.join(f'{x}\t{s}\n' for x,s in removed))
PY
