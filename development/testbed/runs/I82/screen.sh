#!/bin/bash
# Worktree candidate only; this neither tags nor releases a tarball.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
W=$T/src/wt/I82
K=$T/toolchains/cuda-12.9.1-glibc241
R=$T/runs/I82/screen-r1
B=$T/builds/I82-Mixed
candidate=${1:?exact tree SHA}
base=${2:?exact HEAD SHA}
exec 9>/tmp/relion-opt-build-or-bench.lock
flock -w 7200 9
[[ $(git -C "$W" rev-parse HEAD) == "$base" && $(git -C "$W" write-tree) == "$candidate" ]]
git -C "$W" diff --quiet
[[ ! -e $R && ! -e $B ]]
for v in ${!RELION_@}; do unset "$v"; done
unset CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CFLAGS CXXFLAGS LDFLAGS
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET RELION_EXE
export OPENBLAS_NUM_THREADS=1 LD_LIBRARY_PATH="$K/lib64"
power() {
    [[ $(</sys/class/power_supply/AC/online) == 1 && $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
}
power
mkdir -p "$R/src" "$B"
git -C "$W" archive "$candidate" | tar -xf - -C "$R/src"
A=$R/src
printf '%s\n' "$candidate" > "$R/source.tree"
cmake -P "$A/tests/cuda-profile.cmake"
cmake -S "$A" -B "$B" -DCUDAToolkit_ROOT="$K" -DCMAKE_CUDA_COMPILER="$K/bin/nvcc" \
    '-DCUDA_ARCH=60;89' -DPASCAL_FP32_GEMM=ON -DRELION_NATIVE_ARCH_VALUE=haswell \
    -DGUI=OFF -DFETCH_WEIGHTS=OFF -DCMAKE_BUILD_TYPE=Release > "$B/configure.log" 2>&1
cmake --build "$B" --parallel 10 --target refine refine_mpi > "$B/build.log" 2>&1
(
    cd "$B"
    sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256
    sha256sum -c executables.sha256
    for exe in relion_refine relion_refine_mpi; do
        "$K/bin/cuobjdump" --list-elf "bin/$exe" > "$exe.cubins"
        grep -q 'sm_60\.' "$exe.cubins"
        grep -q 'sm_89\.' "$exe.cubins"
    done
)
printf '%s\n' "$candidate" > "$B/source.tree"
printf 'I82_BUILD_VERIFIED %s\n' "$candidate"
for fd3 in 0 2; do
    power
    "$T/gpu_lock.sh" env RELION_I82_FINE_JOBS=2 RELION_H13_FD3="$fd3" \
        RELION_BIN="$B/bin" OUTDIR="$R/fd3-$fd3/run" bash "$T/fixtures/regimes/G3.sh" > "$R/fd3-$fd3.log" 2>&1
    python3 "$A/tests/check_fine_job_runs.py" "$R/fd3-$fd3.log" --min-calls 100
    grep -q '^ FourierBoxSize: iteration=1 ' "$R/fd3-$fd3.log"
    grep -Eq 'A2_STATS.*gemm_calls=[1-9][0-9]*' "$R/fd3-$fd3.log"
done
C=$T/runs/I62/smoke-r1
(cd "$C" && sha256sum -c restart.sha256)
mkdir "$R/rib"
power
(
    cd "$T/datasets/EMPIAR-10028/30k"
    "$T/gpu_lock.sh" env RELION_I82_FINE_JOBS=2 RELION_A2_BATCH=0 \
        mpirun --allow-run-as-root -n 3 "$B/bin/relion_refine_mpi" --o "$R/rib/run" \
        --continue "$C/consensus/run_it001_optimiser.star" --auto_iter_max 3 \
        --dont_combine_weights_via_disc --pool 10 --gpu 0 --j 2
    echo EXIT_CODE 0
) > "$R/rib/run.log" 2>&1
python3 "$A/tests/check_fine_job_runs.py" "$R/rib/run.log" --min-calls 100
if grep -aq 'I49 cuFFT error' "$R/rib/run.log"; then exit 1; fi
printf 'I82_LOCAL_AUDIT_PASS %s\n' "$candidate"
