#!/usr/bin/env bash
# Untimed order-7 same-call parity and matched two-update maps (C1 and D2).
set -euo pipefail
T=/opt/relion-opt-tools/testbed
H=$T/runs/H5
B=$T/builds/H5Order7
D=$(realpath -m "${1:?fresh output directory}")
sha=${2:?pinned source commit}
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
[[ $(<"$B/source.sha") == "$sha" ]]
mkdir "$D"
(cd "$B"; sha256sum -c executables.sha256) | tee "$D/build.txt"
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
cd "$P"
for f in "$T/fixtures/sub1000.star" Refine3D/job019/run_class001.mrc MaskCreate/job020/mask.mrc; do test -s "$f"; done
sha256sum "$T/fixtures/sub1000.star" Refine3D/job019/run_class001.mrc MaskCreate/job020/mask.mrc > "$D/input.sha256"
for sym in C1 D2; do
    for arm in off repeat on check; do
        r=$D/$sym/$arm
        mkdir -p "$r"
        opts=()
        case $arm in
            off|repeat) opts=(RELION_H5_ORDER7=0);;
            check) opts=(RELION_BB1_CHECK=1);;
        esac
        printf '%s\n' "${opts[@]}" > "$r/env.txt"
        "$T/gpu_lock.sh" env "${opts[@]}" mpirun --allow-run-as-root -n 3 "$B/bin/relion_refine_mpi" \
          --i "$T/fixtures/sub1000.star" --ref Refine3D/job019/run_class001.mrc --o "$r/run" \
          --auto_refine --split_random_halves --auto_iter_max 2 --healpix_order 7 --auto_local_healpix_order 7 \
          --sigma_ang 0.46875 --ini_high 10 --low_resol_join_halves 0 --sym "$sym" \
          --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent --oversampling 1 \
          --offset_range 2 --offset_step 2 --gpu 0 --j 4 --pool 10 --preread_images --dont_combine_weights_via_disc \
          --random_seed 1 --pad 1 > "$r/run.log" 2>&1
        for i in 001 002; do
            grep -Eq '^_rlnHealpixOrder +7 *$' "$r/run_it${i}_sampling.star"
            test -s "$r/run_it${i}_data.star"
            test -s "$r/run_it${i}_half1_class001.mrc"
            test -s "$r/run_it${i}_half2_class001.mrc"
        done
        if [[ $arm == check ]]; then
            grep -a -o 'H5_TREE_CHECK coarse_order=7 blocks=[0-9]*' "$r/run.log" | sort | uniq -c > "$r/engagement.txt"
            ! grep -q 'BB1_CHECK: culled direction selection differs' "$r/run.log"
        fi
        echo "H5_ORDER7_MPI_RUN_PASS $sym $arm"
    done
done
status=0
python3 "$H/score-tree.py" "$D" > "$D/parity.log" 2>&1 || status=1
# Existing helper postprocesses iteration 2 for matched on/off only.
bash "$H/postproc-order8.sh" "$D" | tee "$D/fsc.log" || status=1
sha256sum -c "$D/input.sha256"
[[ $status == 0 ]] || exit "$status"
# Keep the compared iteration-2 half-maps in these intentionally truncated runs.
python3 - "$D" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1]); deleted=[]
for sym in ('C1','D2'):
    for arm in ('off','repeat','on','check'):
        leaf = p/sym/arm
        for x in sorted([*leaf.glob('run_it001*.mrc'), *(leaf/'pp').glob('*.mrc')]):
            if x.is_file() and not x.is_symlink():
                deleted.append((str(x.relative_to(p)),x.stat().st_size))
                x.unlink()
(p/'deleted.tsv').write_text(''.join(f'{x}\t{size}\n' for x,size in deleted))
PY
echo H5_ORDER7_LIVE_PARITY_PASS
