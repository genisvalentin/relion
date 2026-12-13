#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
R=$T/runs/Q5b-coarse-workspace
export RELION_BIN=$T/builds/Q5b-coarse-workspace/bin
export LD_LIBRARY_PATH=/opt/cuda/current/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export NTHREADS=4 SUBSET=sub1000 RELION_EXE=relion_refine
unset EXTRA_FLAGS LAUNCH RELION_D2C_IMPL RELION_D2C_CFG RELION_D2C_KSPLIT RELION_D2C_CHECK RELION_D2C_DBG RELION_D2C_VERBOSE RELION_ACC_SERIAL
unset RELION_A1_CHECK RELION_A1_FP32 RELION_Q5_COARSE_WORKSPACE

grep -Fxq 'BUILD_EXIT=0' "$R/build.log"
"$RELION_BIN/relion_refine" --version
sha256sum "$RELION_BIN/relion_refine"
run_one() {
    local regime=$1 family=$2 mode=$3 rep=$4
    shift 4
    local out=$R/$regime/$family/$mode/$rep
    mkdir -p "$out"
    local opt=(-u RELION_Q5_COARSE_WORKSPACE)
    if [[ $mode == on ]]; then opt=(RELION_Q5_COARSE_WORKSPACE=1); fi
    printf '%s %s %s %s\n' "$regime" "$family" "$mode" "$rep"
    env "${opt[@]}" OUTDIR="$out" "$@" "$T/gpu_lock.sh" bash -c '
        nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv,noheader,nounits -lms 500 >"$OUTDIR/gpu.csv" &
        pid=$!
        trap '\''kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :'\'' EXIT
        bash "$1"
      ' _ "$T/fixtures/regimes/$regime.sh" >"$out/stdout.txt" 2>"$out/stderr.txt"
    grep -Fxq 'EXIT_CODE 0' "$out/stdout.txt"
    test -s "$out/run_it001_data.star"
    test -s "$out/run_it001_class001.mrc"
}
if [[ ${1:-} == controls ]]; then
    for mode in off on; do
        run_one L5 serial "$mode" rep1 RELION_ACC_SERIAL=1
        run_one L5 legacy "$mode" rep1 RELION_D2C_IMPL=0 RELION_D2C_VERBOSE=1
        run_one L5 expanded_check "$mode" rep1 RELION_D2C_IMPL=2 RELION_D2C_CHECK=1
        run_one L5 tuning_debug "$mode" rep1 RELION_D2C_DBG=1 RELION_D2C_VERBOSE=1
    done
else
    for g in G3 L5; do
        run_one "$g" timed off warmup
        run_one "$g" timed on warmup
        for rep in 1 2 3; do
            if [[ $rep == 2 ]]; then
                run_one "$g" timed on "rep$rep"
                run_one "$g" timed off "rep$rep"
            else
                run_one "$g" timed off "rep$rep"
                run_one "$g" timed on "rep$rep"
            fi
        done
    done
fi
