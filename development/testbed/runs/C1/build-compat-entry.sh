#!/usr/bin/env bash
# Configure and compile a pinned C1 Git tree; this script does not run GPU work.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/C1Arch
D=$T/builds/${1:?fresh build dir name required}
TK=$(realpath -e "${2:?CUDA toolkit root required}")
ARCHS=${3:?CUDA_ARCH list required}
TREE=${4:?expected source tree required}
if [[ ${5:-} != locked ]]; then
  exec flock /tmp/relion-opt-build-or-bench.lock bash "$0" "$1" "$TK" "$ARCHS" "$TREE" locked
fi
check_src() {
  [[ $(git -C "$S" write-tree) == "$TREE" && $(git -C "$S" ls-files --others --exclude-standard) == '' ]]
  git -C "$S" diff --quiet
}
check_src
[[ ! -e $D ]]
mkdir -p "$D"
export PATH="$TK/bin:$PATH"
"$TK/bin/nvcc" --version > "$D/toolkit.txt"
cmake -S "$S" -B "$D" -DCUDA=ON -DCUDAToolkit_ROOT="$TK" "-DCUDA_ARCH=$ARCHS" \
  -DCMAKE_BUILD_TYPE=Benchmarking -DRELION_NATIVE_ARCH=OFF -DALTCPU=OFF -DDoublePrec_ACC=OFF -DFETCH_WEIGHTS=OFF \
  > "$D/cmake.log" 2>&1
FLAGS=$D/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make
case "$ARCHS" in
  60) grep -q '^CUDA_DEFINES.*-DRELION_CUDA_PASCAL_ONLY\b' "$FLAGS" ;;
  *) if grep -q '^CUDA_DEFINES.*-DRELION_CUDA_PASCAL_ONLY\b' "$FLAGS"; then exit 1; fi ;;
esac
for mode in mixed pascal; do
  defs=()
  if [[ $mode == pascal ]]; then defs=(-DRELION_CUDA_PASCAL_ONLY); fi
  c++ -std=c++17 "${defs[@]}" -I "$S" -I "$TK/include" "$S/tests/c1_tf32_dispatch.cpp" -o "$D/test-$mode"
  "$D/test-$mode" | tee "$D/test-$mode.txt"
done
cmake --build "$D" -j "${C1_JOBS:-12}" --target refine refine_mpi > "$D/build.log" 2>&1
check_src
for bin in relion_refine relion_refine_mpi; do
  "$TK/bin/cuobjdump" --list-elf "$D/bin/$bin" > "$D/$bin.cubins"
  nm -D "$D/bin/$bin" > "$D/$bin.dynamic-symbols"
  if [[ $ARCHS == 60 ]]; then
    [[ $(grep -oE 'sm_[0-9]+\.' "$D/$bin.cubins" | sort -u) == 'sm_60.' ]]
    if grep -E ' U cublasLt' "$D/$bin.dynamic-symbols"; then exit 1; fi
    grep -q ' U cublasGemmEx' "$D/$bin.dynamic-symbols"
  fi
done
printf '%s\n' "$TREE" > "$D/source.tree"
(cd "$D" && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256 && sha256sum -c executables.sha256)
printf 'C1_COMPAT_BUILD_PASS %s %s %s\n' "$D" "$TREE" "$ARCHS"
