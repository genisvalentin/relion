#!/usr/bin/env bash
# Configuration builds for the compile guards and allocator diagnostics (under the build/bench lock).
#   off  : builds/A2b-off   Benchmarking, -DA2_BATCH=OFF (A2 compiled out, no cuBLAS link)
#   diag : builds/A2b-diag  Benchmarking + allocator leak check after every expectation (RELION_ALLOCATOR_LEAK_CHECK) + CustomAllocMemGuards=ON
#          (a RelWithDebInfo/DEBUG_CUDA build aborts in production code before A2 runs: deviceAlloc size 0, see runs/A2b/diag_debugcuda)
#   dp   : builds/A2b-dpacc DoublePrec_ACC=ON, compile relion_gpu_util + ml_optimiser objects only (A2 must be compiled out)
set -euo pipefail
T=/opt/relion-opt-tools/testbed
WT=$T/src/wt/A2
COMMON="-DCUDA=ON -DCUDA_ARCH=89 -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc -DCUDAToolkit_ROOT=/opt/cuda/current -DGUI=OFF -DFETCH_WEIGHTS=OFF -DDoublePrec_CPU=ON"
for what in "$@"; do
case $what in
off)  B=$T/builds/A2b-off;  CFG="-DCMAKE_BUILD_TYPE=Benchmarking -DDoublePrec_ACC=OFF -DA2_BATCH=OFF"; TGT="--target refine refine_mpi" ;;
diag) B=$T/builds/A2b-diag; CFG="-DCMAKE_BUILD_TYPE=Benchmarking -DDoublePrec_ACC=OFF -DCustomAllocMemGuards=ON -DCMAKE_CXX_FLAGS=-DRELION_ALLOCATOR_LEAK_CHECK"; TGT="--target refine refine_mpi" ;;
dp)   B=$T/builds/A2b-dpacc; CFG="-DCMAKE_BUILD_TYPE=Benchmarking -DDoublePrec_ACC=ON"; TGT="--target relion_gpu_util" ;;
*) echo "unknown $what" >&2; exit 2 ;;
esac
flock /tmp/relion-opt-build-or-bench.lock bash -c "
set -euo pipefail
cd $WT
[[ -z \$(git status --porcelain -- src CMakeLists.txt cmake) ]] || { echo 'dirty tree' >&2; exit 2; }
cmake -S $WT -B $B $COMMON $CFG > $B.configure.log 2>&1 || { tail -20 $B.configure.log; exit 1; }
grep 'A2 batched' $B.configure.log
cmake --build $B $TGT --parallel 14 > $B.build.log 2>&1 || { grep -m5 -B2 -A5 'error' $B.build.log; exit 1; }
git -C $WT rev-parse HEAD > $B/source.sha
if [[ $what == dp ]]; then
  make -C $B/src/apps __/ml_optimiser.cpp.o __/ml_optimiser_mpi.cpp.o >> $B.build.log 2>&1
else
  (cd $B/bin && sha256sum relion_refine relion_refine_mpi) > $B/executables.sha256
fi
"
echo "$what: built $B @ $(cat $B/source.sha)"
done
