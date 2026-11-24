#!/usr/bin/env bash
# I52 native build (Benchmarking, sm_89) with receipts. Takes the shared lock.
set -euo pipefail
mkdir -p /opt/relion-opt-tools/testbed/runs/I52/build
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/I52; B=$T/builds/I52; R=$T/runs/I52/build
if [[ ${1:-} != --locked ]]; then exec flock /tmp/relion-opt-build-or-bench.lock bash "$0" --locked; fi
SHA=$(git -C "$S" rev-parse HEAD)
[[ -z $(git -C "$S" status --porcelain) ]] || { echo dirty >&2; exit 2; }
{
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON -DCUDA_ARCH=89 \
  -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc -DCUDAToolkit_ROOT=/opt/cuda/current \
  -DGUI=OFF -DFETCH_WEIGHTS=OFF -DDoublePrec_CPU=ON -DDoublePrec_ACC=OFF \
  -DRELION_NVCC_FLAGS_BENCHMARKING="--default-stream per-thread -Xcompiler -fopenmp -DTIMING -DCUDA_BENCHMARK"
cmake --build "$B" --target refine refine_mpi --parallel 12
c++ -std=c++17 -O2 -Wall -Wextra -Werror -pthread -Wl,--wrap=_Znam,--wrap=_Znwm -I"$S" "$S/tests/acc_ctf_cache.cpp" -o "$B/bin/acc_ctf_cache_test"
"$B/bin/acc_ctf_cache_test"
c++ -std=c++17 -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all -pthread -Wl,--wrap=_Znam,--wrap=_Znwm -I"$S" "$S/tests/acc_ctf_cache.cpp" -o "$B/bin/acc_ctf_cache_test_asan"
"$B/bin/acc_ctf_cache_test_asan"
} > "$R/build.log" 2>&1
for e in relion_refine relion_refine_mpi; do
  /opt/cuda/current/bin/cuobjdump --list-elf "$B/bin/$e" > "$R/cubins-$e.txt"; grep -Fq sm_89.cubin "$R/cubins-$e.txt"; done
sha256sum "$B/bin/relion_refine" "$B/bin/relion_refine_mpi" > "$R/executables.sha256"
printf '%s\n' "$SHA" > "$R/source.sha"; printf 'NATIVE_PASS %s\n' "$SHA" | tee "$R/native.pass"
