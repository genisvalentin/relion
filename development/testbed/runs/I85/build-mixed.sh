#!/bin/bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
W=$T/src/wt/I85
B=$T/builds/I85-Mixed
K=$T/toolchains/cuda-12.9.1-glibc241
sha=${1:?exact commit}
exec 9>/tmp/relion-opt-build-or-bench.lock
flock 9
[[ $(git -C "$W" rev-parse HEAD) == "$sha" && -z $(git -C "$W" status --porcelain) ]]
[[ $(</sys/class/power_supply/AC/online) == 1 && $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
for v in ${!RELION_@}; do unset "$v"; done
unset CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CFLAGS CXXFLAGS LDFLAGS
mkdir -p "$B"
cmake -S "$W" -B "$B" -DCUDAToolkit_ROOT="$K" -DCMAKE_CUDA_COMPILER="$K/bin/nvcc" \
    '-DCUDA_ARCH=60;89' -DGUI=OFF -DFETCH_WEIGHTS=OFF -DCMAKE_BUILD_TYPE=Release \
    -DPASCAL_FP32_GEMM=ON -DRELION_NATIVE_ARCH_VALUE=haswell > "$B/configure.log" 2>&1
cmake --build "$B" --parallel 12 --target refine refine_mpi > "$B/build.log" 2>&1
[[ $(git -C "$W" rev-parse HEAD) == "$sha" && -z $(git -C "$W" status --porcelain) ]]
printf '%s\n' "$sha" > "$B/source.sha"
cd "$B"
sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256
sha256sum -c executables.sha256
for name in relion_refine relion_refine_mpi; do
    "$K/bin/cuobjdump" --list-elf "bin/$name" > "$name.cubins"
    grep -q 'sm_60\.' "$name.cubins"
    grep -q 'sm_89\.' "$name.cubins"
done
printf 'I85_BUILD_VERIFIED %s\n' "$sha"
