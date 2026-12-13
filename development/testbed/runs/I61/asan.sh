#!/usr/bin/env bash
# I61: AddressSanitizer build of opt/int19 (relion_refine only; host code incl. the CUDA translation units' host side)
# and the oversampling-0 reproducer under ASan. The first invalid access ASan reports is the root-cause candidate
# (glibc only detects the corruption later, in an unrelated malloc).
# Release build type (RelWithDebInfo turns on DEBUG_CUDA, whose zero-size allocation check aborts in
# computeFourierTransformMap before the E-step: asan-r1).
# usage: asan.sh OUTDIR   (takes the bench lock)
set -uo pipefail
T=/opt/relion-opt-tools/testbed
S=${ASAN_SRC:-$T/src/wt/INT19}
B=${ASAN_BUILD:-$T/builds/I61asan}
D=$(realpath -m "${1:?fresh results dir}")
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
for v in ${!RELION_@}; do unset "$v"; done
unset CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CFLAGS CXXFLAGS LDFLAGS GPU_LOCK_ALLOW_BUSY CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
[[ -z $(git -C "$S" status --porcelain) ]] || { echo "worktree dirty"; exit 1; }
if [[ ! -x $B/bin/relion_refine ]]; then
  rm -rf "$B"; mkdir "$B"
  cmake -S "$S" -B "$B" -DCUDAToolkit_ROOT=/opt/cuda/current -DCUDA_ARCH=89 -DFETCH_WEIGHTS=OFF -DGUI=OFF \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_CXX_FLAGS="-g -fsanitize=address -fno-omit-frame-pointer" \
    -DCMAKE_CUDA_FLAGS="-Xcompiler=-g,-fsanitize=address,-fno-omit-frame-pointer" \
    -DCMAKE_EXE_LINKER_FLAGS="-fsanitize=address" -DCMAKE_SHARED_LINKER_FLAGS="-fsanitize=address" \
    -DCMAKE_INSTALL_PREFIX="$B/install" > "$B/configure.log" 2>&1 || { echo CONFIGURE_FAIL; tail -20 "$B/configure.log"; exit 1; }
  cmake --build "$B" --parallel 12 --target refine > "$B/build.log" 2>&1 || { echo BUILD_FAIL; grep -E " error" "$B/build.log" | head; exit 1; }
  git -C "$S" rev-parse HEAD > "$B/source.sha"
fi
mkdir "$D"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
export ASAN_OPTIONS=protect_shadow_gap=0:detect_leaks=0:halt_on_error=1:abort_on_error=0:symbolize=1
cd "$P"
rc=0
"$T/gpu_lock.sh" "$B/bin/relion_refine" --i "$T/fixtures/sub200.star" --ref Refine3D/job019/run_class001.mrc \
  --K 1 --iter 1 --tau2_fudge 1 --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
  --healpix_order 1 --ini_high 12 --offset_range 1 --offset_step 2 --sym D2 --j 4 --pool 10 --random_seed 1 --pad 1 \
  --o "$D/run" --gpu 0 --oversampling 0 > "$D/run.log" 2>&1 || rc=$?
echo "I61_ASAN exit $rc"
grep -n -m1 -A40 "ERROR: AddressSanitizer" "$D/run.log" | cut -c1-220
rm -f "$D"/run_*.mrc
# object files are rebuildable intermediates (disk rule); keep the binary for follow-up runs
find "$B" -name '*.o' -delete
du -sh "$B" "$D"
