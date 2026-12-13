#!/bin/bash
# Fixed scientific workload: diagnostic only, no crop and no release change.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
name=${1:-rg3-census-r1}
[[ $name =~ ^rg3-census-r[1-9][0-9]*$ ]]
R=$T/runs/I87/$name
S=$T/runs/I82/v13-stage
K=$T/toolchains/cuda-12.9.1-glibc241
exec 9>/tmp/relion-opt-build-or-bench.lock
flock -w 5200 9
[[ ! -e $R && ! -L $R ]]
python3 "$T/tools/clean_runs.py" --min-free-gb 40
[[ $(<"$S/source.sha") == 5119645236dad3e59ba3e5432452261801a40655 ]]
(cd "$S" && sha256sum -c executables.sha256)
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET RELION_EXE
export LD_LIBRARY_PATH="$K/lib64" OPENBLAS_NUM_THREADS=1
export RELION_BIN="$S/install/bin" NTHREADS=4
mkdir -p "$R"
cp "$S/source.sha" "$S/executables.sha256" "$R/"
sha256sum "$T/fixtures/rib_sub1000.star" "$T/fixtures/rib_ref_v2.mrc" > "$R/inputs.sha256"
for arm in default b4 direct; do
    [[ $(</sys/class/power_supply/AC/online) == 1 && $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
    d=$R/$arm
    mkdir -p "$d/cache"
    opt=()
    case $arm in b4) opt=(RELION_A2_BATCH=4);; direct) opt=(RELION_A2_BATCH=0);; esac
    "$T/gpu_lock.sh" env "${opt[@]}" OUTDIR="$d/run" RELION_STAGE_TIMERS=1 RELION_A2_VERBOSE=1 \
        RELION_CTF_CACHE_STATS_DIR="$d/cache" bash "$T/fixtures/regimes/RG3.sh" > "$d/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$d/run.log"
    grep -aq '^ FourierBoxSize:' "$d/run.log"
    grep -aq 'STAGE .*ft: CTF ' "$d/run.log"
    grep -qx 'complete 1' "$d/cache/cache-rank0.txt"
    if [[ $arm == direct ]]; then
        if grep -aq 'A2_STATS' "$d/run.log"; then exit 1; fi
    else
        grep -aEq 'A2_STATS .*gemm_calls=[1-9][0-9]*' "$d/run.log"
        grep -aEq 'A2_PROJ .*Pk=[1-9][0-9]*' "$d/run.log"
    fi
    printf '\n%s\n' "$arm"
    awk '/^ FourierBoxSize:|^A2_PROJ |^A2_STATS |^STAGE .*ft: CTF / {print}' "$d/run.log"
    awk '/^(eligible|hits|inserted|raced|key_cap|byte_cap|allocation|different_size) / {print}' "$d/cache/cache-rank0.txt"
done
python3 "$T/tools/clean_runs.py" --apply "$R"
printf 'I87_RG3_FIXED_GEOMETRY_CENSUS_PASS\n'
