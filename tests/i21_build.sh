#!/usr/bin/env bash
# I21 native build (Benchmarking, sm_89) of refine, refine_mpi and the replay tool, with receipts.
# Usage: tests/i21_build.sh   (takes the shared build/benchmark lock)
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")
B=$T/builds/${I21_BUILD_NAME:-I21-capture}
R=$T/runs/${I21_RUN_NAME:-I21}/build
if [[ ${1:-} != --locked ]]; then export I21_BUILD_NAME I21_RUN_NAME; exec flock /tmp/relion-opt-build-or-bench.lock bash "$0" --locked; fi
mkdir -p "$R"
SHA=$(git -C "$S" rev-parse HEAD)
[[ -z $(git -C "$S" status --porcelain -- src tests CMakeLists.txt) ]] || { echo "dirty source tree" >&2; exit 2; }
NVCC=/opt/cuda/current/bin/nvcc
{
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON -DCUDA_ARCH=89 \
    -DCMAKE_CUDA_COMPILER=$NVCC -DCUDAToolkit_ROOT=/opt/cuda/current \
    -DGUI=OFF -DFETCH_WEIGHTS=OFF -DDoublePrec_CPU=ON -DDoublePrec_ACC=OFF
cmake --build "$B" --target refine refine_mpi --parallel 12
# Same CUDA defines/flags as relion_gpu_util (see its flags.make).
$NVCC -std=c++17 -O2 --generate-code=arch=compute_89,code=[compute_89,sm_89] --default-stream per-thread \
    -Xcompiler -fopenmp -DACC_CPU=1 -DACC_CUDA=2 -DACC_HIP=3 -DHAVE_SINCOS -D_CUDA_ENABLED \
    -I"$S" -I"$B" "$S/tests/i21_replay.cu" -o "$B/bin/i21_replay"
$NVCC -std=c++17 -O2 --generate-code=arch=compute_89,code=[compute_89,sm_89] --default-stream per-thread \
    -Xcompiler -fopenmp -DACC_CPU=1 -DACC_CUDA=2 -DACC_HIP=3 -DHAVE_SINCOS -D_CUDA_ENABLED \
    -I"$S" -I"$B" "$S/tests/i23_edge.cu" -o "$B/bin/i23_edge"
c++ -std=c++17 -O2 -Wall -Wextra -Werror -I"$S" "$S/tests/i21_capture_format_test.cpp" -o "$B/bin/i21_capture_format_test"
"$B/bin/i21_capture_format_test"
} > "$R/build.log" 2>&1
grep -Fq -- '-D_CUDA_ENABLED' "$B/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make"
grep -Fq -- '-O3' "$B/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make"  # I54: host -O3 must come from the CMake default
for e in relion_refine relion_refine_mpi i21_replay i23_edge; do
    $(dirname $NVCC)/cuobjdump --list-elf "$B/bin/$e" > "$R/cubins-$e.txt"
    grep -Fq sm_89.cubin "$R/cubins-$e.txt"
done
sha256sum "$B/bin/relion_refine" "$B/bin/relion_refine_mpi" "$B/bin/i21_replay" "$B/bin/i23_edge" > "$R/executables.sha256"
printf '%s\n' "$SHA" > "$R/source.sha"
printf 'NATIVE_PASS %s\n' "$SHA" | tee "$R/native.pass"
