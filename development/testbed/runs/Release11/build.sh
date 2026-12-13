#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/Release11
D=$T/runs/Release11
REF=${1:?release commit}
A=$D/export/relion-opt-v11
FL=$T/src/wt/Q5-integration/external/fltk
TK12=$T/toolchains/cuda-12.9.1-glibc241
TK13=/opt/cuda/current
[[ $(git -C "$S" rev-parse HEAD) == "$REF" ]]
if [[ ! -e $D/export ]]; then
  mkdir "$D/export"
  git -C "$S" archive --prefix=relion-opt-v11/ "$REF" | tar -x -C "$D/export"
  printf '%s\n' "$REF" > "$D/export/source.sha"
fi
[[ $(<"$D/export/source.sha") == "$REF" ]]
[[ ! -e $A/.git ]]
exec 9>/tmp/relion-opt-build-or-bench.lock
flock 9
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
for v in ${!RELION_@}; do unset "$v"; done
unset CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CFLAGS CXXFLAGS LDFLAGS
cmake -P "$A/tests/cuda-profile.cmake"
configure() {
  local name=$1 tk=$2 arch=$3; shift 3
  local b=$T/builds/$name
  [[ ! -e $b ]]
  mkdir "$b"
  cmake -S "$A" -B "$b" -DCUDAToolkit_ROOT="$tk" "-DCUDA_ARCH=$arch" \
    -DFETCH_WEIGHTS=OFF -DCMAKE_INSTALL_PREFIX="$b/install" -DCMAKE_PREFIX_PATH="$FL" "$@" > "$b/configure.log" 2>&1
}
build() {
  local name=$1 tk=$2 arch=$3 profile=$4 scope=$5 b=$T/builds/$1
  configure "$name" "$tk" "$arch"
  grep -E 'default type|^-- RELION CUDA profile|^-- A2 batched|^-- FLTK_LIBRARIES' "$b/configure.log"
  grep -q -- "-DRELION_CUDA_PROFILE_MAJOR=$profile" "$b/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make"
  if [[ $scope == all ]]; then
    cmake --build "$b" --parallel 12 > "$b/build.log" 2>&1
    cmake --install "$b" > "$b/install.log" 2>&1
    "$b/install/bin/relion_refine" --version | tee "$b/installed-version.txt"
    grep -q 'relion-opt-v11' "$b/installed-version.txt"
    test -x "$b/install/bin/relion"  # GUI target must be present in the standard install
  else
    cmake --build "$b" --parallel 12 --target refine refine_mpi > "$b/build.log" 2>&1
  fi
  printf '%s\n' "$REF" > "$b/source.sha"
  for n in relion_refine relion_refine_mpi; do
    "$tk/bin/cuobjdump" --list-elf "$b/bin/$n" > "$b/$n.cubins"
    actual=$(grep -oE 'sm_[0-9]+\.' "$b/$n.cubins" | tr -cd '0-9\n' | sort -un | paste -sd';')
    [[ $actual == "$arch" ]]
    readelf -d "$b/bin/$n" > "$b/$n.needed"
    if [[ $profile == 6 ]]; then
      if grep -q 'NEEDED.*libcublas' "$b/$n.needed"; then echo "unexpected GEMM dependency in $n"; exit 1; fi
    else
      grep -q 'NEEDED.*libcublas\.so' "$b/$n.needed"
    fi
  done
  (cd "$b" && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256 && sha256sum -c executables.sha256)
  echo "RELEASE_BUILD_PASS $name $arch"
}
if [[ ! -e $T/builds/V11-RejectPascalCUDA13/configure.log ]]; then
  if configure V11-RejectPascalCUDA13 "$TK13" 60; then echo 'CUDA 13 unexpectedly accepted sm_60'; exit 1; fi
fi
grep -F "For Pascal (60/61/62), select a CUDA 12.x toolkit" "$T/builds/V11-RejectPascalCUDA13/configure.log"
[[ -f $T/builds/V11-TuringConfigure/Makefile ]] || configure V11-TuringConfigure "$TK13" 75
grep -F 'Volta/Turing (FP32 batched' "$T/builds/V11-TuringConfigure/configure.log"
[[ -f $T/builds/V11-NativeConfigure/Makefile ]] || configure V11-NativeConfigure "$TK13" native
grep -F 'runtime device dispatch' "$T/builds/V11-NativeConfigure/configure.log"
build V11-Ada "$TK13" 89 8 all
build V11-Pascal "$TK12" 60 6 all
build V11-Mixed "$TK12" '60;89' 8 refine
