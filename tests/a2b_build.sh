#!/usr/bin/env bash
# Build builds/A2b from the A2 worktree under the shared build/bench lock; writes the build receipt inside the lock.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
WT=$T/src/wt/A2
B=${1:-$T/builds/A2b}
shift || true
flock /tmp/relion-opt-build-or-bench.lock bash -c "
set -euo pipefail
cd $WT
if [[ -n \$(git status --porcelain -- src CMakeLists.txt cmake) ]]; then echo 'source tree dirty; commit first' >&2; exit 2; fi
cmake -S $WT -B $B -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON -DCUDA_ARCH=89 -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc -DCUDAToolkit_ROOT=/opt/cuda/current -DGUI=OFF -DFETCH_WEIGHTS=OFF -DDoublePrec_CPU=ON -DDoublePrec_ACC=OFF $* 
cmake --build $B --target refine refine_mpi --parallel 14
git -C $WT rev-parse HEAD > $B/source.sha
(cd $B/bin && sha256sum relion_refine relion_refine_mpi) > $B/executables.sha256
git -C $WT status --porcelain -- src CMakeLists.txt cmake | wc -l > $B/dirty_after_build.txt
"
cat $B/source.sha $B/executables.sha256
