#!/usr/bin/env bash
set -euo pipefail
R=$(realpath "$(dirname "$0")")
T=$(realpath "$R/../..")
B=$T/builds/Q6-grid-diagnostics
EXE=$B/bin/relion_refine_mpi
S=$T/src/wt/Q6-grid-diagnostics
unset GPU_LOCK_ALLOW_BUSY
trap 'rc=$?; printf "%s\n" "$rc" > "$R/diagnostic.exit"' EXIT
set -C
printf '%s\n' "$$" > "$R/launch.pid"
printf 'Diagnostic pipeline PID %s; waiting for the build/benchmark lock\n' "$$"
if flock /tmp/relion-opt-build-or-bench.lock bash -ec '
    cmake -S "$1" -B "$2" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON -DCUDA_ARCH=89 \
        -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc -DCUDAToolkit_ROOT=/opt/cuda/current \
        -DGUI=OFF -DFETCH_WEIGHTS=OFF -DDoublePrec_CPU=ON -DDoublePrec_ACC=OFF \
        -DRELION_NVCC_FLAGS_BENCHMARKING="--default-stream per-thread -Xcompiler -fopenmp -DTIMING -DCUDA_BENCHMARK"
    cmake --build "$2" --target refine_mpi --parallel 6
' build "$S" "$B" > "$R/build.log" 2>&1; then
    printf '0\n' > "$R/build.exit"
else
    rc=$?
    printf '%s\n' "$rc" > "$R/build.exit"
    exit "$rc"
fi
[[ -x $EXE ]]
[[ $(git -C "$S" diff -- src | sha256sum) == $(sed -n '2p' "$R/build-provenance.txt") ]]
/opt/cuda/current/bin/cuobjdump --list-elf "$EXE" > "$R/cubins.txt"
grep -Fq 'sm_89.cubin' "$R/cubins.txt"
sha256sum "$EXE" > "$R/executable.sha256"
printf 'Native sm89 verified; waiting for build/benchmark and GPU locks\n'
flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" python3 -B "$R/diagnostic.py"
