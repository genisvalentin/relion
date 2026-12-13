#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/I60
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
B=$(realpath "${1:?binary build}")
D=$(realpath -m "${2:?fresh results dir}")
mode=${3:-green}
ulimit -c 0
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
mkdir "$D"
(cd "$B"; sha256sum -c executables.sha256) | tee "$D/build-hashes.txt"
cp "$B/source.sha" "$D/source.sha"
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
cd "$P"
base=(--i "$T/fixtures/sub200.star" --ref Refine3D/job019/run_class001.mrc --K 1 --iter 1 --tau2_fudge 1
      --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent
      --healpix_order 1 --ini_high 12 --offset_range 1 --offset_step 2 --sym D2 --j 4 --pool 10 --random_seed 1 --pad 1)
sha256sum "$T/fixtures/sub200.star" Refine3D/job019/run_class001.mrc > "$D/sub-inputs.sha256"
small() {
    local name=$1 expected=$2; shift 2
    mkdir "$D/$name"
    "$T/gpu_lock.sh" "$B/bin/relion_refine" "${base[@]}" --o "$D/$name/run" "$@" > "$D/$name/run.log" 2>&1
    test -s "$D/$name/run_it001_data.star"
    python3 "$S/tests/check_fourier_box_log.py" "$D/$name/run.log" "$expected"
}
# 256 * 1.244 / 12 rounds to radius 27; +10 shells gives model N=74.
# Optics pixel size 1.244531 vs model 1.244 rounds the scoring N up to 76.
# At order 1, a 30-degree coarse step limits the coarse N to 16.
# 256 * 1.244 / 20 rounds to radius 16, or N=32.
small cuda-adaptive 1:1:16:76 --gpu 0 --oversampling 1 --coarse_size 24
[[ $mode == green ]] || exit 2
small cuda-strict 1:1:32:32 --gpu 0 --oversampling 1 --strict_highres_exp 20
small cpu-nooversampling 1:1:76:n/a --oversampling 0
small cpu-adaptive 1:1:16:76 --oversampling 1 --coarse_size 24
for name in cuda-adaptive cuda-strict cpu-nooversampling cpu-adaptive; do
    bash "$T/tools/clean_run.sh" "$D/$name" >> "$D/cleanup.log"
done
sha256sum -c "$D/sub-inputs.sha256"
R=$T/runs/L3/baseline_pad1
sha256sum Extract/job018/particles.star Class3D/job016/run_it025_class001_box256.mrc MaskCreate/job020/mask.mrc "$R/pp/postprocess.star" > "$D/l3-inputs.sha256"
mkdir "$D/l3"
"$T/gpu_lock.sh" env RELION_BIN="$B/bin" NTHREADS=8 OUTDIR="$D/l3/run" bash "$T/fixtures/L3.sh" > "$D/l3/run.log" 2>&1
grep -qx 'EXIT_CODE 0' "$D/l3/run.log"
python3 "$S/tests/check_fourier_box_log.py" "$D/l3/run.log" L3
bash "$T/tools/postproc.sh" "$D/l3/run"
python3 "$T/tools/fsc_metrics.py" --gate "$R" "$D/l3/run" | tee "$D/l3/gate.txt"
grep -q 'strict=PASS' "$D/l3/gate.txt"
sha256sum -c "$D/l3-inputs.sha256"
python3 - "$D" <<'PY'
import sys
from pathlib import Path
p=Path(sys.argv[1]); root=p/'l3/run'
files=sorted([*root.glob('run_it*.mrc'),*(root/'pp').glob('*.mrc'),*root.glob('*.bild')])
(p/'deleted.tsv').write_text(''.join(f'{f.relative_to(p)}\t{f.stat().st_size}\n' for f in files if f.is_file() and not f.is_symlink()))
PY
bash "$T/tools/clean_run.sh" "$D/l3" >> "$D/cleanup.log"
(cd "$B"; sha256sum -c executables.sha256)
echo I60_LOG_QUALIFICATION_PASS
