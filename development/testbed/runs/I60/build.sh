#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/I60
B=$T/builds/I60FourierBoxLog
sha=${1:?pinned Git SHA}
check() {
  [[ $(git -C "$S" rev-parse HEAD) == "$sha" ]]
  [[ -z $(git -C "$S" status --porcelain) ]]
}
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
for v in ${!RELION_@}; do unset "$v"; done
check
mkdir "$B"
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA_ARCH=89 \
    -DCUDAToolkit_ROOT=/opt/cuda/current -DFETCH_WEIGHTS=OFF -DGUI=OFF > "$B/configure.log" 2>&1
cmake --build "$B" --parallel 10 --target refine refine_mpi > "$B/build.log" 2>&1
check
printf '%s\n' "$sha" > "$B/source.sha"
cd "$B"
for exe in bin/relion_refine bin/relion_refine_mpi; do
    strings "$exe" | grep 'FourierBoxSize: iteration=' > "${exe##*/}.log-marker"
done
sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256
sha256sum -c executables.sha256
