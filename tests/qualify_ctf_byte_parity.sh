#!/usr/bin/env bash
# Usage: bash tests/qualify_ctf_byte_parity.sh [--build-only]
set -euo pipefail
S=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")
T=$(realpath "$S/../../..")
B=$T/builds/Q6-ctf-parity
LOCK=/tmp/relion-opt-build-or-bench.lock
CUDA=/opt/cuda/current
EXE=$B/bin/relion_refine_mpi
mkdir -p "$T/runs/Q6-ctf-parity"
export LD_LIBRARY_PATH=$CUDA/lib64:${LD_LIBRARY_PATH:-}

if [[ ${1:-} != --gpu-phase ]]; then
    [[ $# == 0 || ( $# == 1 && $1 == --build-only ) ]]
    R=$(mktemp -d "$T/runs/Q6-ctf-parity/qualification.XXXXXX")
    printf 'Q6 logs: %s\n' "$R"
    export TMPDIR=$R
    git -C "$S" rev-parse HEAD > "$R/revision.txt"
    # Include untracked implementation inputs by requiring a committed checkout.
    test -z "$(git -C "$S" status --porcelain)"
    c++ -std=c++17 -Wall -Wextra -Werror -pthread -I"$S" \
        "$S/tests/acc_ctf_byte_parity.cpp" -o "$R/host-test"
    env -u RELION_CTF_BYTE_PARITY_DIR "$R/host-test" > "$R/host.log" 2>&1
    printf 'Waiting for %s (native build)\n' "$LOCK"
    (
        exec 8<>"$LOCK"
        flock -x 8
        printf 'Build lock acquired\n'
        test "$(git -C "$S" rev-parse HEAD)" = "$(<"$R/revision.txt")"
        test -z "$(git -C "$S" status --porcelain)"
        CC=/usr/bin/cc CXX=/usr/bin/c++ cmake -S "$S" -B "$B" \
            -DCUDA=ON -DCUDA_ARCH=89 -DCMAKE_CUDA_COMPILER="$CUDA/bin/nvcc" \
            -DCUDAToolkit_ROOT="$CUDA" -DGUI=OFF -DFETCH_WEIGHTS=OFF \
            -DDoublePrec_CPU=ON -DDoublePrec_ACC=OFF -DCMAKE_BUILD_TYPE=Benchmarking \
            '-DRELION_NVCC_FLAGS_BENCHMARKING=--default-stream per-thread -Xcompiler -fopenmp -DTIMING -DCUDA_BENCHMARK' \
            > "$R/configure.log" 2>&1
        cmake --build "$B" --parallel "${Q6_JOBS:-6}" --target refine refine_mpi > "$R/build.log" 2>&1
        for name in relion_refine relion_refine_mpi; do
            "$CUDA/bin/cuobjdump" --list-elf "$B/bin/$name" > "$R/$name.cubins.txt"
            grep -q 'sm_89' "$R/$name.cubins.txt"
            "$B/bin/$name" --version >> "$R/versions.txt"
            strings "$B/bin/$name" > "$R/binary-strings.tmp"
            grep -Fxq RELION_CTF_BYTE_PARITY_DIR "$R/binary-strings.tmp"
            rm "$R/binary-strings.tmp"
            sha256sum "$B/bin/$name" >> "$R/executables.sha256"
        done
        test "$(git -C "$S" rev-parse HEAD)" = "$(<"$R/revision.txt")"
        test -z "$(git -C "$S" status --porcelain)"
    )
    printf 'NATIVE_SM89_PASS\n'
    if [[ ${1:-} == --build-only ]]; then exit 0; fi
    printf 'Waiting for %s (matched MPI qualification)\n' "$LOCK"
    unset GPU_LOCK_ALLOW_BUSY
    exec flock "$LOCK" "$T/gpu_lock.sh" bash "$0" --gpu-phase "$R"
fi

# Only entered under both locks by the wrapper above.
[[ /proc/$$/fd/9 -ef $T/gpu.lock ]]
R=$2
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
BASE=$T/runs/L3/baseline_pad1
unset EXTRA_FLAGS NRANKS NTHREADS PREREAD POOL LOCAL_ORDER RANK_WRAPPER GPU_LOCK_ALLOW_BUSY
unset CUDA_VISIBLE_DEVICES CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY CUDA_MPS_ACTIVE_THREAD_PERCENTAGE
# Keep the run on the same default code paths as I37 regardless of caller shell.
for setting in ${!RELION_@}; do unset "$setting"; done
export TMPDIR=$R
if pgrep -af '(^|/)nvidia-cuda-mps-(server|control)( |$)'; then
    printf 'Q6 requires no CUDA MPS server\n' >&2
    exit 1
fi
sha256sum -c "$R/executables.sha256"
{
    nvidia-smi --query-gpu=name,driver_version,compute_cap,memory.total,memory.free --format=csv
    sha256sum "$T/fixtures/L3.sh" "$T/fixtures/sub200.star" "$T/tools/postproc.sh" "$T/tools/fsc_metrics.py" \
        "$BASE/pp/postprocess.star" "$P/Extract/job018/particles.star" "$P/Class3D/job016/run_it025_class001_box256.mrc" \
        "$P/MaskCreate/job020/mask.mrc" "$P/mtf_k2_200kV.star" /opt/relion-opt-tools/relion-fixed/bin/relion_postprocess
    cd "$P"
    awk '$6 ~ /@.*[.]mrcs$/ {sub(/^.*@/,"",$6); print $6}' Extract/job018/particles.star |
        sort -u | xargs -r sha256sum
} > "$R/provenance.txt" 2>&1

check() { python3 -B "$S/tests/check_ctf_byte_parity.py" "$1" "$R/$1/parity" | tee "$R/$1/parity.json"; }
gpu_used() {
    grep -Fq 'Thread 0 on follower 1 mapped to device 0' "$1"
    grep -Fq 'Thread 0 on follower 2 mapped to device 0' "$1"
}
smoke() (
    case=$1; shift
    out=$R/$case
    mkdir -p "$out/parity"
    cd "$P"
    if [[ $case != off ]]; then export RELION_CTF_BYTE_PARITY_DIR="$out/parity"; fi
    if [[ $case == smoke ]]; then
        mkdir "$out/trace"
        export RELION_CTF_TRACE_DIR="$out/trace"
    fi
    mpirun --allow-run-as-root -n 3 "$EXE" --i "$T/fixtures/sub200.star" \
        --ref Refine3D/job019/run_class001.mrc --o "$out/run" --K 1 --iter 1 \
        --tau2_fudge 1 --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
        --oversampling 1 --offset_range 5 --offset_step 2 --sym C1 --healpix_order 3 --ini_high 12 \
        --gpu 0 --j 4 --pool 10 --preread_images --dont_combine_weights_via_disc --random_seed 1 --pad 1 \
        "$@" > "$out/refine.log" 2>&1
    gpu_used "$out/refine.log"
    test -s "$out/run_it001_data.star"
    test -s "$out/run_it001_class001.mrc"
    check "$case"
)
smoke smoke --ctf
smoke no_ctf
smoke off --ctf
printf 'MPI_SMOKE_PASS\n'

mkdir -p "$R/L3/parity"
OUTDIR="$R/L3" RELION_BIN="$B/bin" RELION_CTF_BYTE_PARITY_DIR="$R/L3/parity" \
    bash "$T/fixtures/L3.sh" > "$R/L3/refine.log" 2>&1
grep -Fxq 'EXIT_CODE 0' "$R/L3/refine.log"
gpu_used "$R/L3/refine.log"
for half in 1 2; do test -s "$R/L3/run_half${half}_class001_unfil.mrc"; done
sha256sum -c "$R/executables.sha256"
parity_rc=0
check L3 || parity_rc=$?
python3 -c 'import re, sys; from pathlib import Path
iterations = list(map(int, re.findall(r"^\s*Expectation iteration (\d+)", Path(sys.argv[1]).read_text(), re.M)))
if iterations != list(range(1,22)): sys.exit(f"Expected I37 schedule 1..21, got {iterations}")' "$R/L3/refine.log" || parity_rc=1
printf 'L3_PARITY_EXIT=%s\n' "$parity_rc"

bash "$T/tools/postproc.sh" "$R/L3" > "$R/L3/postprocess.log" 2>&1
grep -Fq 'MaskCreate/job020/mask.mrc' "$BASE/pp/log.txt"
grep -Fq 'MaskCreate/job020/mask.mrc' "$R/L3/pp/log.txt"
python3 "$T/tools/fsc_metrics.py" --gate "$BASE" "$R/L3" | tee "$R/L3/fsc-gate.txt"
test "$parity_rc" -eq 0
printf 'Q6_QUALIFICATION_PASS\n'
