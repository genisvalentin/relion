#!/usr/bin/env bash
# Diagnostic build with host debug info (-g, not -G), host -O3 as in production (I54) of a given worktree, for census call-site attribution.
# Usage: [FP=1] build_debuginfo.sh SRC_WORKTREE BUILD_NAME   (FP=1 adds -fno-omit-frame-pointer for nsys/perf --backtrace=fp)
set -euo pipefail
T=/opt/relion-opt-tools/testbed; S=$1; B=$T/builds/$2
if [[ ${3:-} != --locked ]]; then exec flock /tmp/relion-opt-build-or-bench.lock bash "$0" "$1" "$2" --locked; fi
mkdir -p "$B"
XF=""; [[ ${FP:-0} == 1 ]] && XF="-fno-omit-frame-pointer"
git -C "$S" rev-parse HEAD > "$B/source.sha"
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON -DCUDA_ARCH=89 \
  -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc -DCUDAToolkit_ROOT=/opt/cuda/current \
  -DGUI=OFF -DFETCH_WEIGHTS=OFF -DDoublePrec_CPU=ON -DDoublePrec_ACC=OFF \
  -DCMAKE_CXX_FLAGS="-g $XF" -DCMAKE_C_FLAGS="-g $XF" \
  -DRELION_NVCC_FLAGS_BENCHMARKING="--default-stream per-thread -O3 -g -Xcompiler -fopenmp${XF:+ -Xcompiler $XF} -DTIMING -DCUDA_BENCHMARK" > "$B/configure.log" 2>&1
cmake --build "$B" --target refine refine_mpi --parallel 14 > "$B/build.log" 2>&1
echo BUILT "$(cat "$B/source.sha")"
