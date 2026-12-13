#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/I17-image-ref
B=$T/builds/I17-image-ref
R=$T/runs/I17-image-ref
flock /tmp/relion-opt-build-or-bench.lock bash -c '
    set -e
    S=$1 B=$2 R=$3 T=$4
    printf "LOCK_ACQUIRED %s\n" "$(date -Is)"
    cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON \
        -DCUDA_ARCH=89 -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc \
        -DCUDAToolkit_ROOT=/opt/cuda/current -DGUI=OFF -DCachedAlloc=ON \
        -DBUILD_TESTS=OFF -DFETCH_WEIGHTS=OFF -DCMAKE_INSTALL_PREFIX="$T/install/I17-image-ref" \
        -DRELION_NVCC_FLAGS_BENCHMARKING="--default-stream per-thread -Xcompiler -fopenmp  -DTIMING -DCUDA_BENCHMARK" \
        > "$R/configure.log" 2>&1
    rc=0
    cmake --build "$B" --parallel 8 --target refine refine_mpi > "$R/build.log" 2>&1 || rc=$?
    printf "BUILD_EXIT=%s\n" "$rc" >> "$R/build.log"
    exit "$rc"
' _ "$S" "$B" "$R" "$T" > "$R/build-driver.log" 2>&1
bash "$R/validate.sh" > "$R/validate.log" 2>&1
flock /tmp/relion-opt-build-or-bench.lock env OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 \
    python3 "$R/summarize.py" > "$R/metrics.log" 2>&1
