#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
SRC=$T/src/wt/C1-portability
B=$T/builds/C1-turing-fatbin
EXPECTED=${1:?source commit required}
[[ $(git -C "$SRC" rev-parse HEAD) == "$EXPECTED" ]]
[[ -z $(git -C "$SRC" status --porcelain) ]]
[[ ! -e $B ]]
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
mkdir -p "$B"
export PATH=/opt/cuda/current/bin:$PATH
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
unset GPU_LOCK_ALLOW_BUSY
{
  exec 8<>/tmp/relion-opt-build-or-bench.lock
  flock -x 8
  "$T/gpu_lock.sh" cmake -S "$SRC" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking \
     '-DCUDA_ARCH=75;86;89' -DCUDA=ON -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc \
     -DCUDAToolkit_ROOT=/opt/cuda/current -DCUDA_TOOLKIT_ROOT_DIR=/opt/cuda/current \
     -DALTCPU=OFF -DDoublePrec_ACC=OFF -DFETCH_WEIGHTS=OFF > "$B/cmake.log" 2>&1
  "$T/gpu_lock.sh" cmake --build "$B" -j 12 --target refine refine_mpi > "$B/build.log" 2>&1
}
[[ $(git -C "$SRC" rev-parse HEAD) == "$EXPECTED" ]]
[[ -z $(git -C "$SRC" status --porcelain) ]]
for binary in relion_refine relion_refine_mpi; do
  cuobjdump --list-elf "$B/bin/$binary" > "$B/$binary.cubins"
  for sm in 75 86 89; do grep -q "sm_$sm" "$B/$binary.cubins"; done
done
printf '%s\n' "$EXPECTED" > "$B/source.sha"
(cd "$B" && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256)
grep -q -- '-O3' "$B/src/apps/CMakeFiles/refine_mpi.dir/flags.make"
grep -q -- '-march=x86-64-v3' "$B/src/apps/CMakeFiles/refine_mpi.dir/flags.make"
c++ -std=c++14 -I "$SRC" -I /opt/cuda/current/include "$SRC/tests/c1_tf32_dispatch.cpp" -o "$B/c1_tf32_dispatch"
"$B/c1_tf32_dispatch"
printf 'BUILD_OK %s %s\n' "$B" "$EXPECTED"
