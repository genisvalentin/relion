#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
R=$T/src/wt/Release11
D=$T/runs/Release11/pascal-option
TREE=${1:?expected staged tree}
TK=$T/toolchains/cuda-12.9.1-glibc241
FL=$T/src/wt/Q5-integration/external/fltk
[[ $(git -C "$R" write-tree) == "$TREE" && ! -e $D ]]
mkdir -p "$D/source"
git -C "$R" archive "$TREE" | tar -x -C "$D/source"
printf '%s\n' "$TREE" > "$D/source.tree"
S=$D/source
exec 9>/tmp/relion-opt-build-or-bench.lock
flock 9
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY EXTRA_FLAGS LAUNCH SUBSET
cmake -P "$S/tests/cuda-profile.cmake"
for mode in off on; do
  defs=()
  if [[ $mode == on ]]; then defs=(-DRELION_PASCAL_FP32_GEMM); fi
  for major in 0 5 6 7 8; do
    c++ -std=c++17 -I "$S" "${defs[@]}" "-DRELION_CUDA_PROFILE_MAJOR=$major" -fsyntax-only "$S/tests/cuda-profile.cpp"
    c++ -std=c++17 -I "$S" -I "$TK/include" "${defs[@]}" "-DRELION_CUDA_PROFILE_MAJOR=$major" "$S/tests/c1_tf32_dispatch.cpp" -o "$D/tf32-$mode-$major"
    "$D/tf32-$mode-$major"
  done
done
configure() {
  local b=$T/builds/$1 arch=$2
  shift 2
  [[ ! -e $b ]]
  mkdir "$b"
  cmake -S "$S" -B "$b" -DCUDAToolkit_ROOT="$TK" "-DCUDA_ARCH=$arch" -DFETCH_WEIGHTS=OFF \
    -DCMAKE_INSTALL_PREFIX="$b/install" -DCMAKE_PREFIX_PATH="$FL" "$@" > "$b/configure.log" 2>&1
}
check_defs() {
  local name=$1 want=$2 file=$T/builds/$1/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make
  for opt in RELION_A2_BATCH_ENABLED RELION_PASCAL_FP32_GEMM; do
    actual=0
    if grep -q -- "-D$opt\\b" "$file"; then actual=1; fi
    [[ $actual == "$want" ]]
  done
  echo "V11_PASCAL_CONFIG_PASS $name enabled=$want"
}
configure V11-PascalFlag 60 -DPASCAL_FP32_GEMM=ON
check_defs V11-PascalFlag 1
configure V11-PascalDefault 60
check_defs V11-PascalDefault 0
configure V11-PascalOverride 60 -DPASCAL_FP32_GEMM=ON -DA2_BATCH=OFF
check_defs V11-PascalOverride 0
configure V11-PascalMixedFlag '60;89' -DPASCAL_FP32_GEMM=ON
check_defs V11-PascalMixedFlag 1
B=$T/builds/V11-PascalFlag
cmake --build "$B" --parallel 12 --target refine refine_mpi > "$B/build.log" 2>&1
for n in relion_refine relion_refine_mpi; do
  "$TK/bin/cuobjdump" --list-elf "$B/bin/$n" > "$B/$n.cubins"
  [[ $(grep -oE 'sm_[0-9]+\.' "$B/$n.cubins" | sort -u) == 'sm_60.' ]]
  nm -D "$B/bin/$n" > "$B/$n.symbols"
  grep -q ' U cublasGemmEx' "$B/$n.symbols"
done
printf '%s\n' "$TREE" > "$B/source.tree"
(cd "$B" && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256 && sha256sum -c executables.sha256)
echo V11_PASCAL_OPT_IN_BUILD_PASS
# sm_60 cubins cannot run on Ada; this exercises the opt-in through compute_60
# PTX without pretending to test native Pascal hardware or time.
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
P=$D/g3-jit
mkdir "$P"
"$T/gpu_lock.sh" env NTHREADS=4 RELION_BIN="$B/bin" OUTDIR="$P/run" bash "$T/fixtures/regimes/G3.sh" > "$P/run.log" 2>&1
grep -qx 'EXIT_CODE 0' "$P/run.log"
grep -E '^A2_STATS B=8 .*gemm_calls=[1-9][0-9]* .*rescored=[1-9][0-9]* ' "$P/run.log"
if grep -Eq '^A0_TF32 |^A7_LT ' "$P/run.log"; then exit 1; fi
bash "$T/tools/clean_run.sh" "$P" > "$P/cleanup.log"
echo V11_PASCAL_OPT_IN_ADA_JIT_PASS
