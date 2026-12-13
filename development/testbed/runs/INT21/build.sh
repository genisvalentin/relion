#!/usr/bin/env bash
# INT21: build opt/int21 (worktree src/wt/INT21 = opt/int20 + release/relion-opt-v13: I60 box logging, I82 sparse fine-job rows) with the V11-Ada configuration (Release,
# -O3 -march=x86-64-v3, CUDA_ARCH=89, CUDA 13 at /opt/cuda/current), refine targets only. Takes the bench lock.
# usage: build.sh <pinned sha> [build name, default INT21]
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/${WT:-INT21}
sha=${1:?pinned Git SHA}
B=$T/builds/${2:-INT21}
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
python3 $T/tools/clean_runs.py --min-free-gb 40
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
# disk rule: object files and static archives are rebuildable intermediates
python3 - "$B" <<'E'
import pathlib, sys
n = b = 0
for p in pathlib.Path(sys.argv[1]).rglob('*'):
    if p.is_file() and not p.is_symlink() and p.suffix in ('.o', '.a'):
        b += p.stat().st_size; n += 1; p.unlink()
print(f'removed {n} object/archive files, {b / 1e6:.0f} MB')
E
echo "BUILD_PASS ${2:-INT21} $sha"
