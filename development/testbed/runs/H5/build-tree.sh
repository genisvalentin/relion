#!/usr/bin/env bash
# Exact staged-tree CMake build. Does not change the installed v11 trees.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/H5
B=$T/builds/H5Tree
TREE=${1:?pinned staged tree}
gate() {
  [[ $(git -C "$S" write-tree) == "$TREE" ]]
  git -C "$S" diff --quiet
  [[ -z $(git -C "$S" ls-files --others --exclude-standard) ]]
}
exec 9<>/tmp/relion-opt-build-or-bench.lock
flock 9
gate
mkdir "$B"
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA_ARCH=89 \
  -DCUDAToolkit_ROOT=/opt/cuda/current -DFETCH_WEIGHTS=OFF -DGUI=OFF > "$B/configure.log" 2>&1
cmake --build "$B" --parallel 12 --target refine refine_mpi > "$B/build.log" 2>&1
gate
printf '%s\n' "$TREE" > "$B/source.tree"
(cd "$B" && sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256 && sha256sum -c executables.sha256)
