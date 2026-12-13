#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
R=$T/runs/I17-image-ref
declare -A build=( [baseline]=INT2-bench [candidate]=I17-image-ref )
export LD_LIBRARY_PATH=/opt/cuda/current/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export NTHREADS=4 SUBSET=sub1000 RELION_EXE=relion_refine
unset EXTRA_FLAGS LAUNCH RELION_D2C_IMPL RELION_D2C_CFG RELION_D2C_KSPLIT RELION_D2C_CHECK RELION_D2C_DBG RELION_D2C_VERBOSE RELION_ACC_SERIAL
unset RELION_A1_CHECK RELION_A1_FP32 RELION_Q5_COARSE_WORKSPACE

grep -Fxq 'BUILD_EXIT=0' "$R/build.log"
for b in "${build[@]}"; do
    bin=$T/builds/$b/bin/relion_refine
    "$bin" --version
    sha256sum "$bin"
    elf=$(/opt/cuda/current/bin/cuobjdump --list-elf "$bin")
    printf '%s\n' "$elf"
    grep -q '\.sm_89\.cubin' <<< "$elf"
    if grep -qvE '\.sm_89\.cubin$' <<< "$elf"; then exit 1; fi
done
run_one() {
    local regime=$1 mode=$2 rep=$3
    local out=$R/$regime/timed/$mode/$rep
    mkdir -p "${out%/*}"
    mkdir "$out"
    printf '%s %s %s\n' "$regime" "$mode" "$rep"
    flock /tmp/relion-opt-build-or-bench.lock env RELION_BIN="$T/builds/${build[$mode]}/bin" OUTDIR="$out" "$T/gpu_lock.sh" bash -c '
        nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv,noheader,nounits -lms 500 >"$OUTDIR/gpu.csv" &
        pid=$!
        trap '\''kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :'\'' EXIT
        bash "$1"
      ' _ "$T/fixtures/regimes/$regime.sh" >"$out/stdout.txt" 2>"$out/stderr.txt"
    grep -Fxq 'EXIT_CODE 0' "$out/stdout.txt"
    test -s "$out/run_it001_data.star"
    test -s "$out/run_it001_class001.mrc"
}
for g in G3 L5; do
    run_one "$g" baseline warmup
    run_one "$g" candidate warmup
    for rep in 1 2 3; do
        if [[ $rep == 2 ]]; then
            run_one "$g" candidate "rep$rep"
            run_one "$g" baseline "rep$rep"
        else
            run_one "$g" baseline "rep$rep"
            run_one "$g" candidate "rep$rep"
        fi
    done
done
