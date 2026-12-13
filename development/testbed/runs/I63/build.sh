#!/usr/bin/env bash
# I63: build the census instrumentation branch (wp/I63-mb-census, worktree src/wt/I63) with the V11-Ada configuration
# (default Release type, -O3 -march=x86-64-v3, CUDA_ARCH=89, CUDA 13 at /opt/cuda/current); refine targets only.
# usage: build.sh <pinned sha> [build name, default I63Census]
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/I63
sha=${1:?pinned Git SHA}
B=$T/builds/${2:-I63Census}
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
cd "$B"
sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256
sha256sum -c executables.sha256
echo "I63_BUILD_PASS $sha"
