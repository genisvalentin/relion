#!/bin/bash
# Build builds/D4L from src/wt/D4L (wp/D4-ladder), same configuration as builds/D4M2. Takes both locks.
set -eu
T=/opt/relion-opt-tools/testbed; SRC=$T/src/wt/D4L; B=$T/builds/${BUILD:-D4L}
[ -z "$(git -C $SRC status --porcelain src)" ] || { echo "dirty source tree" >&2; exit 2; }
mkdir -p $B; cd $B
unset GPU_LOCK_ALLOW_BUSY
flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh bash -c "
  cd $B && PATH=/opt/cuda/current/bin:\$PATH cmake $SRC -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA_ARCH=89 -DCMAKE_CUDA_ARCHITECTURES=75 \
     -DCUDA_TOOLKIT_ROOT_DIR=/opt/cuda/current -DALTCPU=OFF -DDoublePrec_ACC=OFF -DFETCH_WEIGHTS=OFF > cmake.log 2>&1 && \
  PATH=/opt/cuda/current/bin:\$PATH make -j12 refine refine_mpi > build.log 2>&1"
git -C $SRC rev-parse HEAD > source.sha
( cd $B && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256 )
grep -h -o -- "-O3" src/apps/CMakeFiles/refine_mpi.dir/flags.make | head -1
grep -h -o -- "-march=x86-64-v3" src/apps/CMakeFiles/refine_mpi.dir/flags.make | head -1 || echo "NO -march=x86-64-v3 in flags.make"
grep -c -i " error" build.log || true
echo BUILD_OK $(cat source.sha)
