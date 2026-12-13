#!/bin/bash
# Build from a fresh source archive and qualify its integrated defaults. No tag or publish.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
W=$T/src/wt/I82
R=$T/runs/I82/v13-stage
Q=$T/runs/I82/qual-r1
K=$T/toolchains/cuda-12.9.1-glibc241
name=relion-opt-v13
sha=${1:?release candidate commit}
trial=171d217344c2f30aa6f05274ac2ae38ebccc04a2
exec 9>/tmp/relion-opt-build-or-bench.lock
flock -w 5400 9
[[ $(git -C "$W" rev-parse "$trial^{tree}") == $(<"$Q/source.tree") && $(grep -c 'strict=PASS' "$Q/fsc-gates.txt") == 3 ]]
[[ $(git -C "$W" rev-parse HEAD) == "$sha" && -z $(git -C "$W" status --porcelain) ]]
power() { [[ $(</sys/class/power_supply/AC/online) == 1 && $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]; }
power
for v in ${!RELION_@}; do unset "$v"; done
unset CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CFLAGS CXXFLAGS LDFLAGS
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET RELION_EXE
export OPENBLAS_NUM_THREADS=1
mkdir "$R"
mkdir "$R/export"
git -C "$W" archive --format=tar --prefix="$name/" "$sha" | gzip -n > "$R/$name.tar.gz"
gzip -t "$R/$name.tar.gz"
tar -xf "$R/$name.tar.gz" -C "$R/export"
A=$R/export/$name
[[ ! -e $A/.git ]]
( cd "$R"; sha256sum "$name.tar.gz" > artifact.sha256; sha256sum -c artifact.sha256 )
printf '%s\n' "$sha" > "$R/source.sha"
cmake -P "$A/tests/cuda-profile.cmake"
args=(-S "$A" -DCUDAToolkit_ROOT="$K" -DCMAKE_CUDA_COMPILER="$K/bin/nvcc" -DGUI=OFF -DFETCH_WEIGHTS=OFF -DCMAKE_BUILD_TYPE=Release -DRELION_NATIVE_ARCH_VALUE=haswell)
cmake "${args[@]}" -B "$R/pascal-default" -DCUDA_ARCH=60 > "$R/pascal-default.log" 2>&1
if grep -q 'RELION_A2_BATCH_ENABLED' "$R/pascal-default/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make"; then
    echo 'Unexpected GEMM in Pascal default'; exit 1
fi
B=$R/build
cmake "${args[@]}" -B "$B" '-DCUDA_ARCH=60;89' -DPASCAL_FP32_GEMM=ON -DCMAKE_INSTALL_PREFIX="$R/install" > "$R/configure.log" 2>&1
cmake --build "$B" --parallel 10 > "$R/build.log" 2>&1
cmake --install "$B" > "$R/install.log" 2>&1
for exe in relion_refine relion_refine_mpi; do
    "$K/bin/cuobjdump" --list-elf "$R/install/bin/$exe" > "$R/$exe.cubins"
    codes=$(grep -oE 'sm_[0-9]+' "$R/$exe.cubins" | sort -u | paste -sd ';')
    [[ $codes == 'sm_60;sm_89' ]]
done
( cd "$R"; sha256sum install/bin/relion_refine install/bin/relion_refine_mpi > executables.sha256; sha256sum -c executables.sha256 )
export LD_LIBRARY_PATH="$K/lib64"
"$R/install/bin/relion_refine" --version | tee "$R/installed-version.txt"
grep -q '5.1.1-relion-opt-v13' "$R/installed-version.txt"
for arm in off on; do
    power
    mkdir "$R/$arm"
    opt=()
    if [[ $arm == off ]]; then opt=(RELION_I82_FINE_JOBS=0); fi
    "$T/gpu_lock.sh" env "${opt[@]}" RELION_BIN="$R/install/bin" NTHREADS=8 OUTDIR="$R/$arm/run" \
        bash "$T/fixtures/L3.sh" > "$R/$arm/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$R/$arm/run.log"
    grep -aq 'I85_NOISE_GRID .* used=1 audited=0' "$R/$arm/run.log"
    python3 "$A/tests/check_fourier_box_log.py" "$R/$arm/run.log" L3
    if grep -aq 'I49 cuFFT error' "$R/$arm/run.log"; then exit 1; fi
    if [[ $arm == on ]]; then
        for rank in 1 2; do
            grep -aq "^I82_FINE_JOBS_USED rank=$rank iter=[1-9][0-9]*$" "$R/$arm/run.log"
        done
    elif grep -aq 'I82_FINE_JOBS_USED' "$R/$arm/run.log"; then
        echo 'Unexpected I82 engagement in opt-out'; exit 1
    fi
    bash "$T/tools/postproc.sh" "$R/$arm/run"
done
python3 "$T/tools/fsc_metrics.py" --gate "$R/off/run" "$R/on/run" | tee "$R/fsc-gate.txt"
grep -q 'strict=PASS' "$R/fsc-gate.txt"
printf 'V13_SOURCE_STAGE_PASS %s\n' "$sha" | tee "$R/verified.txt"
