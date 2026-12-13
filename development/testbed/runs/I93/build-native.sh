#!/usr/bin/env bash
# Native control build: pristine upstream 3dem/relion master c8a33f56 (2026-12-03), worktree src/wt/UPSTREAM, branch
# upstream/master-c8a33f5 (commit 9aa02d00: tree 44070d02 = the GitHub tree). Upstream default build type (Release),
# CUDA_ARCH=89, CUDA 13 at /opt/cuda/current, refine targets only. Random123 v1.14.0 (FetchContent in upstream
# CMakeLists) comes from the verified local copy, because the sandbox cannot resolve github.com. Takes the bench lock.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/UPSTREAM
sha=${1:?pinned Git SHA}
B=$T/builds/${2:-NAT-master}
check() {
  [[ $(git -C "$S" rev-parse HEAD) == "$sha" ]]
  [[ -z $(git -C "$S" status --porcelain) ]]
  [[ $(git -C "$S" rev-parse HEAD^{tree}) == 44070d029cc36f062690ba2c7d43bdf493e6d14a ]]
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
    -DFETCHCONTENT_SOURCE_DIR_RANDOM123=/opt/relion-opt-tools/source-cache/random123-1.14.0 \
    -DFETCHCONTENT_FULLY_DISCONNECTED=ON -DCMAKE_INSTALL_PREFIX="$B/install" > "$B/configure.log" 2>&1
grep -E 'default type|Build type|CMAKE_BUILD_TYPE|Random123|random123' "$B/configure.log" | head -5 || true
cmake --build "$B" --parallel 12 --target refine refine_mpi > "$B/build.log" 2>&1
check
printf '%s\n' "$sha" > "$B/source.sha"
grep -E '^(CXX_FLAGS|CUDA_FLAGS)' "$B/src/apps/CMakeFiles/refine_mpi.dir/flags.make" | cut -c1-300
cd "$B"
sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256
sha256sum -c executables.sha256
python3 - "$B" <<'E'
import pathlib, sys
n = b = 0
for p in pathlib.Path(sys.argv[1]).rglob('*'):
    if p.is_file() and not p.is_symlink() and p.suffix in ('.o', '.a'):
        b += p.stat().st_size; n += 1; p.unlink()
print(f'removed {n} object/archive files, {b / 1e6:.0f} MB')
E
bin/relion_refine --version 2>&1 | head -3 || true
echo "BUILD_PASS ${2:-NAT-master} $sha"
