#!/bin/bash
# D4 mover M2 build: same recipe as runs/D4/mover/build.sh (builds/D4M), worktree src/wt/D4M2 -> builds/D4M2.
# Run under: flock /tmp/relion-opt-build-or-bench.lock bash build.sh
set -e
T=/opt/relion-opt-tools/testbed; W=$T/src/wt/D4M2; B=$T/builds/${BUILD_NAME:-D4M2}
test -z "$(git -C $W status --porcelain -- src CMakeLists.txt cmake)" || { echo DIRTY; exit 1; }
cmake -S $W -B $B -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON -DCUDA_ARCH=89 -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc -DCUDAToolkit_ROOT=/opt/cuda/current -DGUI=OFF -DFETCH_WEIGHTS=OFF -DDoublePrec_CPU=ON -DDoublePrec_ACC=OFF > $B.cmake.log 2>&1 || { mkdir -p $B; cat $B.cmake.log; exit 1; }
cmake --build $B --target refine refine_mpi --parallel 14 > $B/build.log 2>&1 || { grep -n -B2 -A8 'error' $B/build.log | head -80; exit 1; }
test -z "$(git -C $W status --porcelain -- src CMakeLists.txt cmake)" || { echo DIRTY; exit 1; }
git -C $W rev-parse HEAD > $B/source.sha
cd $B && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256
echo BUILD_OK $(cat $B/source.sha)
