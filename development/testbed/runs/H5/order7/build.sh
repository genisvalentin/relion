#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/H5Order7
B=$T/builds/H5Order7
sha=${1:?pinned commit}
gate() {
    [[ $(git -C "$S" rev-parse HEAD) == "$sha" ]]
    [[ -z $(git -C "$S" status --porcelain) ]]
}
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
gate
mkdir "$B"
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA_ARCH=89 \
    -DCUDAToolkit_ROOT=/opt/cuda/current -DFETCH_WEIGHTS=OFF -DGUI=OFF > "$B/configure.log" 2>&1
cmake --build "$B" --parallel 10 --target refine refine_mpi > "$B/build.log" 2>&1
gate
printf '%s\n' "$sha" > "$B/source.sha"
git -C "$S" rev-parse HEAD^{tree} > "$B/source.tree"
cd "$B"
sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256
sha256sum -c executables.sha256
