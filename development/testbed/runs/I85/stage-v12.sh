#!/bin/bash
# Build the exact candidate from its source archive; this stage never publishes or tags it.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
W=$T/src/wt/I85
R=$T/runs/I85/v12-stage
O=$T/runs/I85/qual-r3
K=$T/toolchains/cuda-12.9.1-glibc241
name=relion-opt-v12
commit=${1:?release candidate SHA}
trial=${2:?timed candidate SHA}
exec 9>/tmp/relion-opt-build-or-bench.lock
flock -w 1800 9
[[ $(<"$O/source.sha") == "$trial" && $(grep -c 'strict=PASS' "$O/fsc-gates.txt") == 3 ]]
[[ $(git -C "$W" rev-parse HEAD) == "$commit" && -z $(git -C "$W" status --porcelain) ]]
[[ $(git -C "$W" diff --name-only "$trial" "$commit") == $'README-opt.md\nsrc/apps/CMakeLists.txt' ]]
[[ $(</sys/class/power_supply/AC/online) == 1 && $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
for v in ${!RELION_@}; do unset "$v"; done
unset CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CFLAGS CXXFLAGS LDFLAGS
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET RELION_EXE
export OPENBLAS_NUM_THREADS=1
mkdir "$R"
mkdir "$R/export"
# Verify the code being built is the source-only tarball, without .git.
git -C "$W" archive --format=tar --prefix="$name/" "$commit" | gzip -n > "$R/$name.tar.gz"
gzip -t "$R/$name.tar.gz"
tar -xf "$R/$name.tar.gz" -C "$R/export"
A=$R/export/$name
[[ ! -e $A/.git ]]
( cd "$R"; sha256sum "$name.tar.gz" > artifact.sha256; sha256sum -c artifact.sha256 )
printf '%s\n' "$commit" > "$R/source.sha"
cmake -P "$A/tests/cuda-profile.cmake"
args=(-S "$A" -DCUDAToolkit_ROOT="$K" -DCMAKE_CUDA_COMPILER="$K/bin/nvcc" -DGUI=OFF -DFETCH_WEIGHTS=OFF -DCMAKE_BUILD_TYPE=Release -DRELION_NATIVE_ARCH_VALUE=haswell)
cmake "${args[@]}" -B "$R/pascal-default" -DCUDA_ARCH=60 > "$R/pascal-default.log" 2>&1
if grep -q 'RELION_A2_BATCH_ENABLED' "$R/pascal-default/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make"; then
    echo 'Unexpected GEMM on Pascal default'; exit 1
fi
B=$R/build
cmake "${args[@]}" -B "$B" '-DCUDA_ARCH=60;89' -DPASCAL_FP32_GEMM=ON -DCMAKE_INSTALL_PREFIX="$R/install" > "$R/configure.log" 2>&1
cmake --build "$B" --parallel 12 > "$R/build.log" 2>&1
cmake --install "$B" > "$R/install.log" 2>&1
for exe in relion_refine relion_refine_mpi; do
    "$K/bin/cuobjdump" --list-elf "$R/install/bin/$exe" > "$R/$exe.cubins"
    codes=$(grep -oE 'sm_[0-9]+' "$R/$exe.cubins" | sort -u | paste -sd ';')
    [[ $codes == 'sm_60;sm_89' ]]
done
( cd "$R"; sha256sum install/bin/relion_refine install/bin/relion_refine_mpi > executables.sha256; sha256sum -c executables.sha256 )
export LD_LIBRARY_PATH="$K/lib64"
"$R/install/bin/relion_refine" --version | tee "$R/installed-version.txt"
grep -q '5.1.1-relion-opt-v12' "$R/installed-version.txt"
power() { [[ $(</sys/class/power_supply/AC/online) == 1 && $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]; }
power
"$T/gpu_lock.sh" env RELION_BIN="$R/install/bin" RELION_EXE=relion_refine_mpi LAUNCH='mpirun --allow-run-as-root -n 3' NTHREADS=2 OUTDIR="$R/smoke/run" \
    bash "$T/fixtures/regimes/G3.sh" > "$R/smoke.log" 2>&1
grep -qx 'EXIT_CODE 0' "$R/smoke.log"
grep -aq 'I85_NOISE_GRID .* used=1 audited=0' "$R/smoke.log"
test -s "$R/smoke/run/run_it001_class001.mrc"
if grep -aq 'I49 cuFFT error' "$R/smoke.log"; then exit 1; fi
printf 'V12_SOURCE_STAGE_PASS %s\n' "$commit" | tee "$R/verified.txt"
