#!/usr/bin/env bash
# INT14: build opt/int14 (worktree src/wt/INT14 = v12 + I66 + I77 + I78) with the V11-Ada configuration (Release, -O3 -march=x86-64-v3,
# CUDA_ARCH=89, CUDA 13 at /opt/cuda/current), refine targets only, plus the same-call unit test
# tests/i66_body_prior.cpp linked like relion_refine (bin/i66_body_prior).
# usage: build.sh <pinned sha> [build name, default INT14]
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/INT14
sha=${1:?pinned Git SHA}
B=$T/builds/${2:-INT14}
check() {
  [[ $(git -C "$S" rev-parse HEAD) == "$sha" ]]
  [[ -z $(git -C "$S" status --porcelain) ]]
}
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
for v in ${!RELION_@}; do unset "$v"; done
unset CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CFLAGS CXXFLAGS LDFLAGS
check
[[ ! -e $B ]]
mkdir "$B"
cmake -S "$S" -B "$B" -DCUDAToolkit_ROOT=/opt/cuda/current -DCUDA_ARCH=89 -DFETCH_WEIGHTS=OFF -DGUI=OFF \
    -DCMAKE_INSTALL_PREFIX="$B/install" > "$B/configure.log" 2>&1
grep -E 'default type|^-- RELION CUDA profile|^-- A2 batched' "$B/configure.log"
cmake --build "$B" --parallel 12 --target refine refine_mpi > "$B/build.log" 2>&1
check
printf '%s\n' "$sha" > "$B/source.sha"
# same host flags as the V11-Ada control
diff <(grep -E '^(CXX_FLAGS|CUDA_FLAGS)' "$T/builds/V11-Ada/src/apps/CMakeFiles/refine_mpi.dir/flags.make") \
     <(grep -E '^(CXX_FLAGS|CUDA_FLAGS)' "$B/src/apps/CMakeFiles/refine_mpi.dir/flags.make")
# unit test: refine's compile flags and link line with refine.cpp.o replaced by the test object
F=$B/src/apps/CMakeFiles/refine.dir/flags.make
eval "mpicxx $(sed -n 's/^CXX_DEFINES = //p' "$F") $(sed -n 's/^CXX_INCLUDES = //p' "$F") $(sed -n 's/^CXX_FLAGS = //p' "$F") \
      -c '$S/tests/i66_body_prior.cpp' -o '$B/i66_body_prior.o'"
link=$(cat "$B/src/apps/CMakeFiles/refine.dir/link.txt")
[[ $link == *"CMakeFiles/refine.dir/refine.cpp.o -o ../../bin/relion_refine "* ]]
link=${link/CMakeFiles\/refine.dir\/refine.cpp.o -o ..\/..\/bin\/relion_refine /$B/i66_body_prior.o -o ../../bin/i66_body_prior }
(cd "$B/src/apps" && eval "$link")
cd "$B"
sha256sum bin/relion_refine bin/relion_refine_mpi bin/i66_body_prior > executables.sha256
sha256sum -c executables.sha256
echo "INT14_BUILD_PASS $sha"
