#!/bin/bash
# relion-opt v16: build from a fresh source archive (no .git) with the consumer CMake recipe, verify cubins/version/log lines,
# then run the installed default on FIX-BG-L3 (strict FSC vs pinned baseline and the opt/int24 qualification run q14 maps
# are gone, so vs pinned + same-session native NAT.1 of q10) and an L2-MBSMOKE multi-body update (runs/I66/l3.py --updates 1).
set -euo pipefail
T=/opt/relion-opt-tools/testbed
W=$T/src/wt/REL16
R=$T/runs/REL16/stage
K=$T/toolchains/cuda-12.9.1-glibc241
name=relion-opt-v16
sha=${1:?release candidate commit}
exec 9>/tmp/relion-opt-build-or-bench.lock
flock -w 5400 9
[[ $(git -C "$W" rev-parse HEAD) == "$sha" && -z $(git -C "$W" status --porcelain) ]]
power() { [[ $(</sys/class/power_supply/AC/online) == 1 ]]; }
power
python3 "$T/runs/REL16/classify.py" "$R" --preflight
for v in ${!RELION_@}; do unset "$v"; done
unset CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CFLAGS CXXFLAGS LDFLAGS
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET RELION_EXE
export OPENBLAS_NUM_THREADS=1
[[ ! -e $R ]]
mkdir -p "$R/export"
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
grep 'relion-opt build info' "$R/pascal-default.log"
B=$R/build
cmake "${args[@]}" -B "$B" '-DCUDA_ARCH=60;89' -DCMAKE_INSTALL_PREFIX="$R/install" > "$R/configure.log" 2>&1
grep 'relion-opt build info' "$R/configure.log"
cmake --build "$B" --parallel 10 > "$R/build.log" 2>&1
cmake --install "$B" > "$R/install.log" 2>&1
rm -rf "$R/pascal-default"
for exe in relion_refine relion_refine_mpi; do
    "$K/bin/cuobjdump" --list-elf "$R/install/bin/$exe" > "$R/$exe.cubins"
    codes=$(grep -oE 'sm_[0-9]+' "$R/$exe.cubins" | sort -u | paste -sd ';')
    [[ $codes == 'sm_60;sm_89' ]]
done
( cd "$R/install"; sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256; sha256sum -c executables.sha256 )
cp "$R/source.sha" "$R/install/source.sha"
export LD_LIBRARY_PATH="$K/lib64"
"$R/install/bin/relion_refine" --version | tee "$R/installed-version.txt"
grep -q '5.1.1-relion-opt-v16' "$R/installed-version.txt"
ln -sfn "$R/install" "$T/builds/REL16"
# 1) FIX-BG-L3, installed default
power
mkdir "$R/bg"
"$T/gpu_lock.sh" env RELION_BIN="$R/install/bin" NTHREADS=8 OUTDIR="$R/bg/run" bash "$T/fixtures/L3.sh" > "$R/bg/run.log" 2>&1
grep -qx 'EXIT_CODE 0' "$R/bg/run.log"
grep -h 'WALL_SECONDS' "$R/bg/run.log"
grep -a '^RELION version\|^RELION-OPT' "$R/bg/run.log" | tee "$R/bg/log-lines.txt"
grep -q 'RELION-OPT build: .*CUDA_ARCH=60,89' "$R/bg/log-lines.txt"
grep -q 'RELION-OPT environment override: RELION_BIN=' "$R/bg/log-lines.txt"   # the harness's binary path
if grep 'override: ' "$R/bg/log-lines.txt" | grep -qv 'override: RELION_BIN='; then echo 'unexpected override'; exit 1; fi
if grep -aq -P '\x00' "$R/bg/log-lines.txt"; then echo 'NUL in log lines'; exit 1; fi
[[ $(grep -c '^RELION-OPT device: follower [12] ' "$R/bg/log-lines.txt") == 2 ]]
grep -aq 'I93_D2CACT mode=1' "$R/bg/run.log"
grep -aq 'I93_FAUXPACK rank=1 mode=1' "$R/bg/run.log"
python3 "$A/tests/check_fourier_box_log.py" "$R/bg/run.log" L3
if grep -aq 'I49 cuFFT error\|CPU reconstruct' "$R/bg/run.log"; then exit 1; fi
bash "$T/tools/postproc.sh" "$R/bg/run" > "$R/bg/postprocess.log" 2>&1
python3 "$T/tools/fsc_metrics.py" --gate "$T/runs/L3/baseline_pad1" "$R/bg/run" | tee "$R/fsc-gate-pinned.txt"
python3 "$T/tools/fsc_metrics.py" --gate "$T/runs/I93/q10/NAT.1" "$R/bg/run" | tee "$R/fsc-gate-native.txt"
grep -q 'strict=PASS' "$R/fsc-gate-pinned.txt"
grep -q 'strict=PASS' "$R/fsc-gate-native.txt"
# 2) L2-MBSMOKE: one multi-body update from the frozen 288-grid restart, installed default
power
(cd "$T" && ./gpu_lock.sh python3 -u runs/I66/l3.py "$R/mbsmoke" --build REL16 --updates 1) > "$R/mbsmoke.log" 2>&1
tail -5 "$R/mbsmoke.log"
grep -a '^RELION-OPT' -r "$R/mbsmoke" --include=*.log | head -8 || true
python3 "$T/tools/clean_runs.py" --apply "$R/bg" | tail -1
python3 "$T/runs/REL16/classify.py" "$R" > "$R/classification.out" 2>&1
python3 "$T/tools/clean_runs.py" --apply "$R/mbsmoke"
printf 'V16_SOURCE_STAGE_PASS %s\n' "$sha" | tee "$R/verified.txt"