#!/usr/bin/env bash
# C1 configure checks, native cubins and host dispatch tests, using only CUDA_ARCH.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/C1Arch
B=$T/builds/${1:?build dir name required}
TK=$(realpath -e "${2:?CUDA toolkit root required}")
ARCHS=${3:?CMake CUDA_ARCH list required}
SHA=${4:?source SHA required}
if [[ ${5:-} != locked ]]; then
  unset GPU_LOCK_ALLOW_BUSY
  exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$1" "$TK" "$ARCHS" "$SHA" locked
fi
check_source() {
  [[ $(git -C "$S" rev-parse HEAD) == "$SHA" && -z $(git -C "$S" status --porcelain) ]]
}
check_source
[[ ! -e $B && $(</sys/class/power_supply/AC/online) == 1 ]]
mkdir -p "$B"
export PATH="$TK/bin:$PATH"
common=(-S "$S" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDAToolkit_ROOT="$TK" -DCUDA=ON -DALTCPU=OFF -DDoublePrec_ACC=OFF -DFETCH_WEIGHTS=OFF)
"$TK/bin/nvcc" --version > "$B/toolkit.txt"
"$TK/bin/nvcc" --list-gpu-code >> "$B/toolkit.txt"
if [[ $ARCHS == '75;86;89' ]]; then
  for bad in 60 61-real 60-virtual; do
    ! cmake "${common[@]}" -B "$B/reject-$bad" "-DCUDA_ARCH=$bad" > "$B/reject-$bad.log" 2>&1
    grep -F "CUDA_ARCH target '$bad' is not supported" "$B/reject-$bad.log"
  done
  cmake "${common[@]}" -B "$B/valid-suffixed" '-DCUDA_ARCH=75-real;89-virtual' > "$B/valid-suffixed.log" 2>&1
  grep -F -- 'arch=compute_75,code=[sm_75]' "$B/valid-suffixed/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make"
  grep -F -- 'arch=compute_89,code=[compute_89]' "$B/valid-suffixed/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make"
fi
cmake "${common[@]}" -B "$B" "-DCUDA_ARCH=$ARCHS" > "$B/cmake.log" 2>&1
cmake --build "$B" -j 12 --target refine refine_mpi > "$B/build.log" 2>&1
check_source
IFS=';' read -r -a targets <<< "$ARCHS"
for binary in relion_refine relion_refine_mpi; do
  "$TK/bin/cuobjdump" --list-elf "$B/bin/$binary" > "$B/$binary.cubins"
  for sm in "${targets[@]}"; do grep -q "sm_$sm[.]" "$B/$binary.cubins"; done
done
c++ -std=c++14 -I "$S" -I "$TK/include" "$S/tests/c1_tf32_dispatch.cpp" -o "$B/c1_tf32_dispatch"
"$B/c1_tf32_dispatch"
printf '%s\n' "$SHA" > "$B/source.sha"
(cd "$B" && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256 && sha256sum -c executables.sha256)
printf 'C1_BUILD_OK %s %s %s\n' "$B" "$SHA" "$ARCHS"
